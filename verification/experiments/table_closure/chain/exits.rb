# frozen_string_literal: true

require_relative "binding"

module Chain
  class Exits < Binding
    attr_reader :stats, :classification

    def build
      super
      @graph = bound_graph
    end

    # Return all syntactic result expressions. Collect explicit returns
    # even in discarded statements. Never guess a missing return site.
    def collect(node, tail)
      case node
      when Prism::StatementsNode
        node.body.each_with_index { |child, i| collect(child, tail && i == node.body.size - 1) }
      when Prism::IfNode, Prism::UnlessNode
        collect(node.statements, tail)
        collect(node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause, tail)
      when Prism::ElseNode
        collect(node.statements, tail)
      when Prism::BeginNode
        throw :skip, :ensure if node.ensure_clause
        collect(node.statements, tail && !node.else_clause)
        collect(node.else_clause, tail) if node.else_clause
        handler = node.rescue_clause
        while handler
          collect(handler.statements, tail)
          handler = handler.subsequent
        end
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        throw :skip, :compound_return if args.size > 1 || args.first.is_a?(Prism::SplatNode)
        @visited << node
        collect(args.first, true)
      else
        @values_out << node if tail
      end
    end

    def attempt(key, node, id)
      parts = ResponseRoute.nodes(node)
      return :nested if parts.any? { |n| n != node && %i[def_node class_node module_node singleton_class_node].include?(n.type) }
      return :retry if parts.any? { _1.is_a?(Prism::RetryNode) }
      @visited = Set.new
      @values_out = []
      catch(:skip) do
        collect(node.body, true)
        return :hidden_return unless @visited == parts.grep(Prism::ReturnNode).to_set
        return :empty if @values_out.empty?
        @rebound = parts.filter_map { _1.name if _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.to_set
        @graph.rows[id] = []
        needs = [:body_identity, :exit_coverage, :post_state, :ordinary_control]
        needs << :rescue_coverage if parts.any? { _1.is_a?(Prism::RescueNode) }
        @values_out.each { edge(id, :return, key, _1, needs) }
        return needs.include?(:rescue_coverage) ? :rescue : :early
      end
    end

    def exits
      original = @graph
      @graph = Graph.new
      @graph.rows.merge!(original.rows)
      @stats = Hash.new(0)
      @classification = {}
      defs.each do |key, nodes|
        id = method_id(key)
        next if key.last == "initialize" || !nodes.one?
        next unless original.rows.fetch(id).any? { _1.stop == :control_flow }
        result = attempt(key, nodes.first, id)
        if @graph.rows.fetch(id).any? { |e| e.source && !original.rows.key?(e.source) }
          @graph.rows[id] = original.rows.fetch(id)
          result = :outside
        end
        @stats[result] += 1
        @classification[id] = result
      end
      @graph
    ensure
      @graph = original
    end

    def compare(reference)
      copy = exits
      table = copy.close
      fresh = table.except(*graph.close.keys)
      changed = copy.rows.keys.select { |id| copy.rows[id] != graph.rows[id] }
      { stats: stats, fresh: fresh.values.map { _1.requires.include?(:rescue_coverage) }.tally,
        remaining: changed.reject { fresh.key?(_1) }.flat_map { |id| copy.barriers(id, table) }.tally,
        replay: replay(reference, copy) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Exits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  p scan.compare(inventory(ARGV.last))
end
