# frozen_string_literal: true

require_relative "source"
require_relative "../input"
require_relative "../transitions"

module Chain
  class Arrays < Source
    attr_reader :operations, :starts

    def build
      @operations = {}
      @starts = []
      super
    end

    def operation(node)
      return unless node.is_a?(Prism::CallNode) && node.receiver && !node.safe_navigation?
      args = node.arguments&.arguments || []
      if node.name == :map && args.empty? && node.block.is_a?(Prism::BlockArgumentNode)
        symbol = node.block.expression
        return :strings if symbol.is_a?(Prism::SymbolNode) && symbol.unescaped == "to_s"
      end
      return if node.block
      return :join if node.name == :join && (args.empty? || (args.one? && args.first.is_a?(Prism::StringNode)))
      return :index if node.name == :[] && args.one? && args.first.is_a?(Prism::IntegerNode)
      return node.name if args.empty? && %i[first last compact uniq reverse].include?(node.name)
    end

    def edge(target, kind, key, expr, requires = [])
      chain = []
      current = expr
      while (op = operation(current))
        chain.unshift(op)
        current = current.receiver
      end
      unless chain.empty?
        reason = if receiver_slot(current, key)
                   :slot
                 elsif current.is_a?(Prism::ArrayNode)
                   :literal
                 elsif current.is_a?(Prism::CallNode)
                   current.block ? :block : (origin(current, key) ? :external : :nested)
                 elsif current.is_a?(Prism::LocalVariableReadNode)
                   :local
                 else
                   :other
                 end
        starts << [chain.first, reason]
      end
      if !chain.empty? && (id = receiver_slot(current, key))
        needs = requires + [:array_dispatch, :stable_elements, :lexical_self]
        needs += [:after_initialization, :field_identity] if id.start_with?("v:")
        needs << :string_conversion if chain.include?(:strings)
        graph.add(target, kind, source: id, requires: needs)
        operations[graph.rows.fetch(target).last.object_id] = chain
        return
      end
      super
    end

    def element(type)
      atom = type&.match(/\A::Array\[([^\[\]]+)\]\z/)&.[](1)
      atom if Graph.exact?(atom)
    end

    def apply(type, steps)
      steps.each do |op|
        atom = element(type)
        return unless atom
        type = case op
               when :first, :last, :index then atom == "nil" ? "nil" : "#{atom} | nil"
               when :join then "::String"
               when :strings then "::Array[::String]"
               when :compact then atom == "nil" ? nil : type
               when :uniq, :reverse then type
               end
      end
      type
    end

    def valid_literal?(tag) = Graph.exact?(tag)

    def combine(types)
      return "bool" if types.size > 1 && (types - %w[true false bool]).empty?
      types.first if types.one?
    end

    def answer(id, table)
      edges = graph.rows.fetch(id)
      return if edges.any?(&:stop)
      sources = []
      types = edges.map do |edge|
        return if edge.literal && !valid_literal?(edge.literal)
        next edge.literal if edge.literal
        input = table[edge.source]
        return unless input
        sources << input
        apply(input.type, operations.fetch(edge.object_id, []))
      end.uniq
      type = combine(types)
      return unless type
      Answer.new(type, sources.flat_map { _1.decisions.to_a }.to_set,
                 (edges.flat_map(&:requires) + sources.flat_map { _1.requires.to_a }).to_set,
                 (sources.map(&:depth).max || -1) + 1)
    end

    def close(seeds)
      table = seeds.to_h do |id, type|
        raise "Invalid seed" unless graph.rows.key?(id) && element(type)
        [id, Answer.new(type, Set[id], Set.new, 0)]
      end
      queue = graph.rows.keys
      queue.each do |id|
        next if table.key?(id)
        next unless (result = answer(id, table))
        table[id] = result
        queue.concat(graph.dependents[id].to_a)
      end
      table
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  scan = Chain::Arrays.new.initialize_mode([:branch, :short_circuit])
  scan.scan(tree)
  graph = scan.build
  base = scan.close({})
  reference = inventory(project)
  seeds = reference.filter_map do |id, (status, type, _)|
    [id, type] if graph.rows.key?(id) && !base.key?(id) && status == :typed && scan.element(type)
  end.to_h
  all = scan.close(seeds).except(*base.keys, *seeds.keys)
  give = seeds.map do |id, type|
    scan.close({id => type}).values.count { _1.decisions.include?(id) } - 1
  end
  p starts: scan.starts.map(&:first).tally, why: scan.starts.map(&:last).tally
  p paths: scan.operations.values.flatten.tally, seeds: seeds.size, give: give.tally,
    total: all.size, operations: all.values.count { _1.requires.include?(:array_dispatch) },
    kinds: all.keys.map { _1[0] }.tally,
    checks: all.map { |id, a| reference.dig(id, 0) == :typed ? (a.type == reference[id][1] ? :agree : :different) : :unchecked }.tally
end
