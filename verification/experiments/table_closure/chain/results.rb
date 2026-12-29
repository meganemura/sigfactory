# frozen_string_literal: true

require_relative "reads"
require_relative "../transitions"

module Chain
  class Results < Source
    CONVERT = { to_i: "::Integer", to_f: "::Float", to_s: "::String", to_sym: "::Symbol" }.freeze
    BOOLEAN = %i[nil? blank? present? empty?].to_h { [_1, "bool"] }.freeze

    def build
      @uses = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      result = super
      if expr.is_a?(Prism::CallNode) && expr.receiver && !expr.arguments && !expr.block &&
         !expr.safe_navigation? && (CONVERT.key?(expr.name) || BOOLEAN.key?(expr.name))
        last = graph.rows.fetch(target).last
        @uses << [target, last, expr] if last.stop == :receiver
      end
      result
    end

    def compare(types, reference, restricted:)
      selected = @uses.select do |_, _, call|
        types.key?(call.name) && (!restricted || @receiving.key?(call.message_loc.start_offset))
      end
      replacements = selected.to_h { |_, edge, call| [edge.object_id, call.name] }
      alternative = Graph.new
      graph.rows.each do |target, edges|
        edges.each do |edge|
          if (name = replacements[edge.object_id])
            alternative.add(target, edge.kind, literal: types.fetch(name),
                            requires: edge.requires + [:"normal_#{name}", :result_coverage])
          else
            alternative.add(target, edge.kind, **edge.to_h.except(:kind))
          end
        end
      end
      base = graph.close
      after = alternative.close
      raise "Base changed" unless base.all? { |k, v| after[k] == v }
      fresh = after.except(*base.keys)
      direct = selected.map(&:first).uniq
      checks = fresh.map do |id, answer|
        status, type = reference[id]
        next :unchecked unless status == :typed && Graph.exact?(type)
        answer.type == type ? :agree : :different
      end.tally
      { edges: selected.size, names: selected.map { _1.last.name }.tally,
        targets: direct.size, gained: fresh.size, downstream: (fresh.keys - direct).size,
        kinds: fresh.keys.map { _1[0] }.tally, checks: checks }
    end

    def report(tree, modules, reference)
      reads = Reads.new(:origin).initialize_mode([:branch, :short_circuit])
      reads.scan(tree)
      reads.build
      reads.inventory(tree, modules)
      @receiving = reads.receiving
      parents = {}
      ResponseRoute.nodes(tree).each do |node|
        node.compact_child_nodes.each { parents[_1.object_id] = node }
      end
      linked = @uses.map { _1.last.message_loc.start_offset }.to_set
      uses = @receiving.select { |_, node| CONVERT.key?(node.name) || BOOLEAN.key?(node.name) }
      p placement: uses.map { |offset, node|
        next :linked if linked.include?(offset)
        next :safe if node.safe_navigation?
        next :arguments if node.arguments || node.block
        parents[node.object_id]&.type || :unknown
      }.tally
      p receiver_uses: @receiving.values.map(&:name).select { CONVERT.key?(_1) || BOOLEAN.key?(_1) }.tally
      [true, false].each do |restricted|
        [CONVERT, BOOLEAN, CONVERT.merge(BOOLEAN)].each do |types|
          p restricted: restricted, result: compare(types, reference, restricted: restricted)
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  scan = Chain::Results.new.initialize_mode([:branch, :short_circuit])
  scan.scan(tree)
  scan.build
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  scan.report(tree, modules, inventory(project))
end
