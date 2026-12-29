# frozen_string_literal: true

require_relative "cross_drop"

module Chain
  class FieldGate < CrossDrop
    attr_reader :events

    def evidence(node, positive)
      if node.is_a?(Prism::InstanceVariableReadNode) && positive
        [node.name, :truth]
      elsif node.is_a?(Prism::CallNode) && node.receiver.is_a?(Prism::InstanceVariableReadNode) &&
            !node.arguments && !node.block && !node.safe_navigation?
        if (node.name == :nil? && !positive) || (node.name == :present? && positive)
          [node.receiver.name, :predicate]
        end
      end
    end

    def assume(state, predicate, positive)
      pair = evidence(predicate, positive)
      pair ? state.merge([pair].to_h) : state
    end

    def walk(node, state)
      case node
      when nil, Prism::SelfNode, Prism::InstanceVariableReadNode, Prism::LocalVariableReadNode,
           Prism::TrueNode, Prism::FalseNode, Prism::NilNode, Prism::IntegerNode, Prism::SymbolNode, Prism::StringNode
        state
      when Prism::DefNode, Prism::ModuleNode, Prism::ClassNode, Prism::SingletonClassNode,
           Prism::BlockNode, Prism::LambdaNode
        {}
      when Prism::ConstantReadNode
        @frame ? state : {}
      when Prism::ParenthesesNode
        walk(node.body, state)
      when Prism::LocalVariableWriteNode
        walk(node.value, state)
      when Prism::StatementsNode
        node.body.reduce(state) { |s, child| walk(child, s) }
      when Prism::IfNode, Prism::UnlessNode
        positive = node.is_a?(Prism::IfNode)
        rest = positive ? node.subsequent : node.else_clause
        after = walk(node.predicate, state)
        walk(node.statements, assume(after, node.predicate, positive))
        walk(rest, assume(after, node.predicate, !positive))
        if !rest && node.statements&.body&.first.is_a?(Prism::ReturnNode)
          assume(after, node.predicate, !positive)
        else
          {}
        end
      when Prism::ElseNode
        walk(node.statements, state)
      when Prism::AndNode, Prism::OrNode
        after = walk(node.left, state)
        walk(node.right, assume(after, node.left, node.is_a?(Prism::AndNode)))
        {}
      when Prism::InstanceVariableWriteNode
        after = walk(node.value, state)
        if node.value.is_a?(Prism::CallNode) && node.value.name == :new && !node.value.safe_navigation?
          after.merge(node.name => :constructor)
        else
          after.reject { |k, _| k == node.name }
        end
      when Prism::CallNode
        before = walk(node.receiver, state)
        args = node.arguments&.arguments || []
        dest = origin(node, @key)
        ids = parameters[dest]
        valid = ids && ids.size == args.size && !node.block && !node.safe_navigation? &&
                args.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
        args.each_with_index do |arg, i|
          if arg.is_a?(Prism::InstanceVariableReadNode)
            @events << [field(@key, arg.name), valid ? ids[i] : nil, before.fetch(arg.name, :unknown)]
          end
          before = walk(arg, before)
        end
        return {} unless @frame
        if node.receiver.is_a?(Prism::InstanceVariableReadNode) && !node.safe_navigation? &&
           args.empty? && !node.block && !@nil_methods.include?(node.name.to_s)
          before = before.merge(node.receiver.name => :prior_send)
        end
        node.safe_navigation? || node.block ? {} : before
      else
        node.compact_child_nodes.each { walk(_1, {}) }
        {}
      end
    end

    def collect(frame: false, nil_methods: Set.new)
      @frame = frame
      @nil_methods = nil_methods
      @events = []
      defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        @key = key
        walk(bodies.first.body, {})
      end
      events
    end

    def report_gates(modules, reference)
      answer = nil
      measure(modules, reference) do |seeds, all|
        targets = all.keys - graph.close.keys - seeds.keys
        collect
        direct = events.select { _1[1] }
        answer = { all: events.map(&:last).tally, local: direct.map(&:last).tally,
                   targets: direct.select { targets.include?(_1[1]) }.map(&:last).tally,
                   target_edges: targets.sum { graph.rows.fetch(_1).size } }
        methods = modules.fetch("NilClass").fetch("objects").flat_map { modules.dig(_1, "methods")&.keys || [] }.to_set
        collect(frame: true, nil_methods: methods)
        answer[:framed] = events.map(&:last).tally
        answer[:framed_local] = events.select { _1[1] }.map(&:last).tally
        answer[:framed_targets] = events.select { targets.include?(_1[1]) }.map(&:last).tally
        grouped = events.group_by { _1[1] }
        answer[:complete] = targets.count do |id|
          uses = grouped.fetch(id, [])
          uses.none? { _1.last == :unknown } && uses.map(&:first).tally == graph.rows.fetch(id).map(&:source).tally
        end
      end
      answer
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::FieldGate.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.report_gates(modules, inventory(ARGV.last))
end
