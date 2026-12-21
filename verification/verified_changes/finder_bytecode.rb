# frozen_string_literal: true

require_relative "effective_routes"

module VerifiedChanges
  class FinderBytecode < EffectiveRoutes
    Body = Data.define(:receiver, :key, :slot)

    def self.source(node)
      return unless node.is_a?(Prism::DefNode) && !node.receiver && (k = key(node))
      write = node.body.body.first
      receiver = write.value.receiver
      calls = []
      while receiver.is_a?(Prism::CallNode)
        return if receiver.safe_navigation? || receiver.arguments || receiver.block
        calls.unshift(receiver.name)
        receiver = receiver.receiver
      end
      case receiver
      when Prism::InstanceVariableReadNode then base = [:ivar, receiver.name]
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        return unless /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(receiver.slice)
        base = [:constant, *receiver.slice.split("::").map(&:to_sym)]
      else return
      end
      Body.new([base, calls], k.to_sym, write.name)
    end

    def self.send_op(name, argc = 0, flag = 16)
      [:opt_send_without_block, { mid: name, flag: flag, orig_argc: argc }]
    end

    def self.decode(iseq)
      return unless iseq && iseq[9..12] == [:method, [], {}, []]
      ops = iseq.last.reject { _1.is_a?(Integer) || %i[RUBY_EVENT_LINE RUBY_EVENT_CALL RUBY_EVENT_RETURN].include?(_1) }
      return unless ops.size >= 9
      tail = ops.pop(8)
      return unless tail[2] in [:putobject, Symbol]
      return unless tail[6] in [:setinstancevariable, Symbol, Integer]
      return unless tail == [[:putself], send_op(:params, 0, 28), tail[2],
                             [:opt_aref, { mid: :[], flag: 16, orig_argc: 1 }],
                             send_op(:find, 1), [:dup], tail[6], [:leave]]
      case ops.shift
      in [:getinstancevariable, Symbol => name, Integer] then base = [:ivar, name]
      in [:opt_getconstant_path, Array => parts] then base = [:constant, *parts]
      else return
      end
      calls = ops.map do |op|
        return unless op in [:opt_send_without_block, {mid: Symbol}]
        return unless op == send_op(op.last[:mid])
        op.last[:mid]
      end
      Body.new([base, calls], tail[2].last, tail[6][1])
    end

    def self.certify(pairs)
      return if pairs.empty?
      code = +"import FinderBytecode\nopen FinderBytecode\n"
      ids = {}
      pairs.each_with_index do |(expected, actual), i|
        left, right = [expected, actual].map do |b|
          "⟨#{b.deconstruct.map { |v| ids[v] ||= ids.size }.join(', ')}⟩"
        end
        code << "def match#{i} := agree #{left} #{right}\n"
        code << "example : (decide (run (emit #{right}) [] = some #{left})) = #{expected == actual} := by decide\n"
      end
      Constructor.verify(code, models: ReaderContracts::MODELS +
        %w[CallbackRoot FinderCallback RouteCapture RouteFamily ResourceProjection RouteSnapshot RouteRecheck CallbackSnapshot EffectiveRoutes FinderBytecode])
    end

    def self.capture(controller, routes, node)
      return unless defined?(RubyVM::InstructionSequence) && (expected = source(node))
      method = controller.instance_method(node.name)
      return unless method.owner == controller && method.original_name == node.name
      actual = decode(RubyVM::InstructionSequence.of(method)&.to_a)
      return unless actual == expected
      certify([[expected, actual]])
      sample(controller, routes, actual.key.to_s, method)
    rescue NameError
      nil
    end

    def self.inventory(root)
      counts = Hash.new(0)
      pairs = []
      measure(root) do |node|
        next unless key(node)
        expected = source(node)
        iseq = RubyVM::InstructionSequence.compile(node.slice).to_a.last.grep(Array)
        op = iseq.find { _1.first == :definemethod }
        actual = decode(op&.last)
        pairs << [expected, actual] if expected && actual
        counts[expected && actual == expected ? :matched : :unsupported] += 1
      end
      certify(pairs)
      { app: File.basename(root), compiled_reads: counts }
    end
  end
end

puts JSON.pretty_generate(ARGV.map { VerifiedChanges::FinderBytecode.inventory(_1) }) if $PROGRAM_NAME == __FILE__
