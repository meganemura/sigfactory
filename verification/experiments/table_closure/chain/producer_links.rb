# frozen_string_literal: true

require_relative "call_links"

module Chain
  module FormalRead
    def formal(read, key)
      return unless read.is_a?(Prism::LocalVariableReadNode) && read.depth.zero?
      return if @rebound.include?(read.name)
      nodes = defs.fetch(key)
      return unless nodes.one?
      return if ResponseRoute.nodes(nodes.first).grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
      params = nodes.first.parameters
      return unless params
      values = params.requireds + params.optionals + params.keywords + params.posts
      return unless values.any? { _1.respond_to?(:name) && _1.name == read.name }
      parameter_id(key, read.name)
    end
  end

  class ProducerLinks < CallLinks
    include FormalRead

    attr_reader :links

    def build
      @links = {}.compare_by_identity
      super
    end

    def self.block_tail(call)
      return unless call.is_a?(Prism::CallNode) && !call.safe_navigation?
      block = call.block
      return unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)
      exits = %i[break_node next_node redo_node retry_node return_node rescue_node ensure_node]
      return if ResponseRoute.nodes(block).any? { exits.include?(_1.type) }
      block.body.body.last
    end

    def producer(expr, key, stop)
      if stop == :local_binding
        id = formal(expr, key)
        return [:formal, id, [:lexical_binding, :no_hidden_write]] if id
      end
      return unless stop == :complex_call && (tail = self.class.block_tail(expr))
      if %i[transaction with_lock].include?(expr.name)
        slot = receiver_slot(tail, key)
        return [:transaction, slot, [:dispatch, :ordinary_block_exit, :rollback_nil, :lexical_self]] if slot
      elsif %i[select reject filter].include?(expr.name) && !expr.arguments
        slot = receiver_slot(expr.receiver, key)
        return [:filter, slot, [:array_filter, :dispatch, :ordinary_block_exit, :element_upper_bound]] if slot
      elsif %i[map collect].include?(expr.name) && !expr.arguments
        slot = receiver_slot(tail, key)
        return [:map, slot, [:array_map, :dispatch, :ordinary_block_exit, :array_of_result]] if slot
      end
      nil
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      graph.rows.fetch(target).drop(first).each do |e|
        next unless e.stop && !links.key?(e)
        links[e] = producer(expr, key, e.stop)
      end
      result
    end

    def self.read(root, project)
      extract(root, project) do |scan, graph, _, ids, extra, demands|
        g = InputCut.project(graph, ids, extra, demands)
        proposals = {}.compare_by_identity
        g.rows.each do |target, edges|
          edges.each do |edge|
            kind, source, assumptions = scan.links[edge]
            next unless source && source != target && g.rows.key?(source)
            proposals[edge] = [kind, source, assumptions]
          end
        end
        [g, proposals]
      end
    end

    # Availability only. Never send these transformations to Graph#close
    # as equality edges: map wraps, filter widens and rollback admits nil.
    def self.apply(graph, proposals, kinds)
      g = Graph.new
      graph.rows.each do |id, edges|
        g.rows[id] = edges.map do |e|
          kind, source, assumptions = proposals[e]
          next e unless kind && kinds.include?(kind)
          e.with(stop: nil, source: source, requires: e.requires + assumptions)
        end
      end
      g
    end

    def self.report(runs, projects)
      kinds = %i[formal transaction filter map]
      trials = [[], *kinds.map { [_1] }, kinds].map do |which|
        graphs = runs.map { |g, links| apply(g, links, which) }
        [which, graphs.sum { Minimum.new(_1).forced.size }, *LinkGain.measure(graphs)]
      end
      ids = runs.each_with_index.flat_map { |(g,_),i| g.rows.keys.map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(ids, projects)
      trials.each do |which, forced, base, followers|
        p kinds: which, forced: forced, free: CohortCurve.counts(base, masks),
          followers: CohortCurve.counts(followers, masks)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::ProducerLinks.read(*_1) }
  Chain::ProducerLinks.report(runs, pairs.map(&:last))
end
