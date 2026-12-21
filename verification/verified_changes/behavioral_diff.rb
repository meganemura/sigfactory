# frozen_string_literal: true

require "json"
require_relative "behavioral_contracts"
require_relative "behavioral_guards"
require_relative "../experiments/method_ast/constructor"

module VerifiedChanges
  # Closed, pure, single-class expression experiment. Never execute the inputs.
  class BehavioralDiff
    class Unknown < StandardError; end

    class UnknownCall < Unknown
      attr_reader :shape, :selector, :node

      def initialize(node, reason)
        @selector = node.name
        @node = node
        receiver = node.receiver&.type || :implicit
        api = %i[== != blank? present? presence empty? include?].include?(node.name) ? node.name : :other
        @shape = [receiver, api, node.arguments&.arguments&.size || 0].join("/")
        super(reason)
      end
    end

    DOMAIN = [nil, false, true].freeze
    SCOPE = "Normal return only. Entry domains are assumed (zero = no arguments, nullable = nil/false/true, boolean = false/true). RBS conformance is unchecked. Assumes faithful Prism projection, exact local dispatch and standard ! and nil?. Excludes other inputs and effects."
    attr_reader :kind, :owner, :methods_by_name

    def initialize(source, partial: false, rails: false)
      @rails = rails
      tree = Prism.parse(source)
      raise Unknown, "invalid source" unless tree.success?
      top = tree.value.statements.body
      klass = top.first
      if partial
        owners = top.select { _1.is_a?(Prism::ClassNode) || _1.is_a?(Prism::ModuleNode) }
        raise Unknown, "ambiguous owner" unless owners.one?
        klass = owners.first
      end
      unless (partial || (top.one? && klass.is_a?(Prism::ClassNode) && !klass.superclass)) &&
             klass.body.is_a?(Prism::StatementsNode) &&
             (klass.constant_path.is_a?(Prism::ConstantReadNode) ||
              (partial && klass.constant_path.slice.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)+\z/)))
        raise Unknown, "expected one simple class"
      end
      @owner = klass.constant_path.slice.to_sym
      @kind = klass.type
      @methods_by_name = {}
      klass.body.body.each do |node|
        next if partial && !(node.is_a?(Prism::DefNode) && !node.receiver)
        unless node.is_a?(Prism::DefNode) && !node.receiver && !@methods_by_name.key?(node.name)
          raise Unknown, "unsupported declaration or duplicate method"
        end
        @methods_by_name[node.name] = node
      end
    end

    def arity(name)
      node = @methods_by_name.fetch(name) { raise Unknown, "missing definition" }
      args = node.parameters&.compact_child_nodes || []
      unless args.empty? || args.one? && args.first.is_a?(Prism::RequiredParameterNode)
        raise Unknown, "expected zero or one positional input"
      end
      args.size
    end

    def method_expr(name, stack = [])
      @remaining = 512 if stack.empty?
      raise Unknown, "recursive or deep call" if stack.include?(name) || stack.size >= 16
      arity(name)
      node = @methods_by_name.fetch(name)
      args = node.parameters&.compact_child_nodes || []
      return [:literal, nil] unless node.body
      if node.body.is_a?(Prism::StatementsNode)
        return sequence(node.body.body, args.first&.name, stack + [name])
      end
      expr(node.body, args.first&.name, stack + [name])
    end

    def expr(node, param, stack)
      @remaining -= 1
      raise Unknown, "expression budget exceeded" if @remaining.negative?
      sub = ->(child) { expr(child, param, stack) }
      case node
      when Prism::StatementsNode
        return sub.call(node.body.first) if node.body.one?
      when Prism::ParenthesesNode
        return sub.call(node.body)
      when Prism::LocalVariableReadNode
        return [:input] if node.name == param && node.depth.zero?
      when Prism::NilNode then return [:literal, nil]
      when Prism::TrueNode then return [:literal, true]
      when Prism::FalseNode then return [:literal, false]
      when Prism::IfNode, Prism::UnlessNode
        guard = sub.call(node.predicate)
        positive = node.is_a?(Prism::IfNode)
        tail = positive ? node.subsequent : node.else_clause
        tail = tail.statements if tail.is_a?(Prism::ElseNode)
        body = node.statements ? sub.call(node.statements) : [:literal, nil]
        other = tail ? sub.call(tail) : [:literal, nil]
        return positive ? [:branch, guard, body, other] : [:branch, guard, other, body]
      when Prism::OrNode, Prism::AndNode
        return [node.is_a?(Prism::OrNode) ? :fallback : :both, sub.call(node.left), sub.call(node.right)]
      when Prism::CallNode
        raise Unknown, "unsupported send" if node.safe_navigation? || node.block || node.attribute_write?
        if @rails && node.receiver && !node.arguments && %i[blank? present? presence].include?(node.name)
          return [:predicate, node.name.to_s.delete_suffix("?"), sub.call(node.receiver)]
        end
        if node.receiver && !node.arguments && %i[! nil?].include?(node.name)
          return [node.name == :! ? :negate : :isNil, sub.call(node.receiver)]
        end
        args = node.arguments&.arguments || []
        if !node.receiver || node.receiver.is_a?(Prism::SelfNode)
          raise UnknownCall.new(node, "missing definition") unless methods_by_name.key?(node.name)
          raise Unknown, "call arity mismatch" unless args.size == arity(node.name)
          return [:call, method_expr(node.name, stack), args.empty? ? [:literal, nil] : sub.call(args.first)]
        end
        raise UnknownCall.new(node, "unsupported expression: call_node")
      end
      raise Unknown, "unsupported expression: #{node&.type}"
    end

    def self.run(term, x)
      op, a, b = term
      case op
      when :input then x
      when :literal then a
      when :negate then !run(a, x)
      when :isNil then run(a, x).nil?
      when :fallback then run(a, x) || run(b, x)
      when :both then run(a, x) && run(b, x)
      when :predicate
        v = run(b, x)
        case a
        when "blank" then !v
        when "present" then !!v
        when "presence" then v || nil
        end
      when :guards
        a.each { |guard, positive, result| return run(result, x) if !!run(guard, x) == positive }
        run(b, x)
      when :branch then run(a, x) ? run(b, x) : run(term.fetch(3), x)
      when :call then run(a, run(b, x))
      else raise Unknown, "unknown operator"
      end
    end

    def self.value(v)
      v.nil? ? "none" : "(some #{v})"
    end

    def self.lean(term)
      op, *args = term
      return "(predicate .#{args.first} #{lean(args.last)})" if op == :predicate
      if op == :guards
        guards = args.first.map { |g, pos, ret| "⟨#{lean(g)}, #{pos}, #{lean(ret)}⟩" }
        return "(lower #{lean(args.last)} [#{guards.join(', ')}])"
      end
      return "(.literal #{value(args.first)})" if op == :literal
      "(.#{op}#{args.map { |arg| " #{lean(arg)}" }.join})"
    end

    def self.compare(before, after, before_rbs = nil, after_rbs = nil, partial: false, rails: false)
      assumptions = rails ? "#{SCOPE} Assumes standard Active Support blank?, present? and presence on nil and booleans." : SCOPE
      a, b = [before, after].map { new(_1, partial: partial, rails: rails) }
      raise Unknown, "class changed" unless a.owner == b.owner && a.kind == b.kind
      code = +"import BehavioralDiff\nopen BehavioralDiff\n"
      names = a.methods_by_name.keys | b.methods_by_name.keys
      if before_rbs || after_rbs
        raise Unknown, "need both RBS snapshots" unless before_rbs && after_rbs
        raise Unknown, "expected class for RBS" unless a.kind == :class_node
        pair = [before_rbs, after_rbs].map { contracts(_1, a.owner) }
        names |= pair.flat_map(&:keys)
      end
      entries = []
      rows = names.map.with_index do |name, i|
        begin
          left, right = [a, b].map { _1.method_expr(name) }
          raise Unknown, "arity changed" unless a.arity(name) == b.arity(name)
          scope = entry_scope(pair, name, a.arity(name))
          inputs = { zero: [nil], boolean: [false, true], nullable: DOMAIN }.fetch(scope)
          changes = inputs.filter_map do |x|
            old = run(left, x)
            new_value = run(right, x)
            { input: x, before: old, after: new_value } unless old == new_value
          end
          witnesses = changes.map { |w| "(#{w.values.map { value(_1) }.join(', ')})" }
          code << "def a#{i} : Expr := #{lean(left)}\ndef b#{i} : Expr := #{lean(right)}\n"
          code << "theorem diff#{i} : restricted .#{scope} a#{i} b#{i} = [#{witnesses.join(', ')}] := by decide\n"
          code << "def same#{i} := preservedOn .#{scope} a#{i} b#{i} diff#{i}\n" if changes.empty?
          entries << "(#{i}, some (restricted .#{scope} a#{i} b#{i}))"
          if scope == :zero
            changes.each { |w| w.delete(:input); w[:arguments] = [] }
          end
          { method: name, domain: scope, verdict: changes.empty? ? :preserved : :changed, witnesses: changes }
        rescue Unknown => e
          entries << "(#{i}, none)"
          { method: name, verdict: :unknown, reason: e.message }
        end
      end
      if partial
        entries << "(#{rows.size}, none)"
        rows << { verdict: :unknown, reason: "Review both files for surrounding declarations, dispatch and effects" }
      end
      visible = rows.each_index.reject { rows[_1][:verdict] == :preserved }
      code << "example : review [#{entries.join(', ')}] = [#{visible.join(', ')}] := by decide\n"
      Constructor.verify(code, models: ["BehavioralDiff"])
      { scope: assumptions, owner: a.owner, rows: rows, review: rows.values_at(*visible) }
    rescue Unknown => e
      { scope: assumptions, review: [{ verdict: :unknown, reason: e.message }] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  rails = !!ARGV.delete("--rails")
  partial = !!ARGV.delete("--partial")
  abort "Usage: ruby behavioral_diff.rb [--partial] [--rails] BEFORE.rb AFTER.rb [BEFORE.rbs AFTER.rbs]" unless [2, 4].include?(ARGV.size)
  puts JSON.pretty_generate(VerifiedChanges::BehavioralDiff.compare(*ARGV.map { File.read(_1) }, partial: partial, rails: rails))
end
