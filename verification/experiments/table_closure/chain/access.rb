# frozen_string_literal: true

require_relative "source"
require_relative "../input"
require_relative "../transitions"

module Chain
  class Access < Source
    attr_reader :generated, :conflicts

    def initialize
      super
      @declarations = Hash.new(0)
      @generated = {}
      @conflicts = 0
    end

    def scan(node, owner = nil, eigen = false)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        raw = node.constant_path.slice
        scope = raw.start_with?("::") ? raw : "#{owner}::#{raw}"
        node.body&.body&.each do |call|
          next unless call.is_a?(Prism::CallNode) && !call.receiver && !call.block
          next unless %i[attr_reader attr_writer attr_accessor].include?(call.name)
          call.arguments&.arguments&.each do |arg|
            next unless arg.is_a?(Prism::SymbolNode) && /\A[a-z_]\w*\z/.match?(arg.unescaped)
            name = arg.unescaped
            @declarations[[scope, false, name]] += 1 unless call.name == :attr_writer
            @declarations[[scope, false, "#{name}="]] += 1 unless call.name == :attr_reader
          end
        end if node.body.is_a?(Prism::StatementsNode)
      end
      super
    end

    def expand
      @declarations.each do |key, count|
        if count != 1 || defs.key?(key)
          @conflicts += 1
          next
        end
        name = key.last
        writer = name.end_with?("=")
        stem = name.delete_suffix("=")
        code = writer ? "def #{name}(value); @#{stem} = value; end" : "def #{name}; @#{stem}; end"
        parsed = Prism.parse(code)
        next unless parsed.success?
        defs[key] << parsed.value.statements.body.first
        generated[method_id(key)] = [writer ? :writer : :reader, field(key, "@#{stem}"), key]
      end
      build
      generated.each do |id, (role, slot, key)|
        target = role == :writer ? slot : id
        graph.rows.fetch(target).each { |e| e.requires << :accessor_contract }
      end
      graph
    end

    def edge(target, kind, key, expr, requires = [])
      if expr.is_a?(Prism::CallNode) && (dest = origin(expr, key)) &&
         generated.dig(method_id(dest), 0) == :reader && expr.arguments
        return graph.add(target, kind, stop: :reader_arguments)
      end
      super
    end

    def contexts
      used = []
      defs.each do |key, nodes|
        next if generated.key?(method_id(key)) || !nodes.one?
        walk = lambda do |node, parent|
          next unless node
          next if [Prism::ClassNode, Prism::ModuleNode, Prism::DefNode, Prism::SingletonClassNode,
                   Prism::BlockNode, Prism::LambdaNode].any? { node.is_a?(_1) }
          if node.is_a?(Prism::CallNode) && (dest = origin(node, key)) &&
             generated.dig(method_id(dest), 0) == :reader && !node.arguments && !node.block && !node.safe_navigation?
            kind = if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
                     :receiver
                   elsif parent.is_a?(Prism::ArgumentsNode)
                     :argument
                   else
                     :other
                   end
            used << [method_id(dest), kind]
          end
          node.compact_child_nodes.each { walk.call(_1, node) }
        end
        walk.call(nodes.first.body, nil)
      end
      used
    end

    def report(reference)
      basic = Source.new.initialize_mode(@enabled)
      basic.defs.merge!(defs)
      old = basic.build
      baseline = old.close
      expand
      ids = old.rows.keys
      readers = generated.select { |_, v| v.first == :reader }
      writers = generated.select { |_, v| v.first == :writer }
      calls = contexts
      uses = readers.keys.flat_map { graph.dependents[_1].to_a } & ids
      current = graph.close.slice(*ids)
      gained = current.keys - baseline.keys
      decision = reference.filter_map do |id, (status, type, _)|
        [id, type] if ids.include?(id) && status == :typed && Graph.exact?(type)
      end.to_h
      seeded = graph.close(decision)
      extra = (seeded.keys & ids) - old.close(decision).keys
      { readers: readers.size, writers: writers.size, conflicts: conflicts,
        writer_inputs: writers.values.flat_map { |_, _, k| graph.rows.fetch(parameter_id(k, :value)) }.map { _1.stop || (_1.source ? :input : :literal) }.tally,
        called: calls.map(&:first).uniq.size, contexts: calls.map(&:last).tally,
        sources: calls.map(&:first).uniq.flat_map { graph.rows.fetch(readers.fetch(_1)[1]) }.map { _1.stop || (_1.source ? :input : :literal) }.tally,
        consumers: uses.size, consumer_blocks: uses.flat_map { graph.barriers(_1, seeded) }.tally,
        gains: gained.size, lost: (baseline.keys - current.keys).size, seeded_extra: extra.size,
        checks: extra.map { reference.dig(_1, 0) }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Access.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  p scan.report(inventory(ARGV.last))
end
