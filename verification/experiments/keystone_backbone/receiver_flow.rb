# frozen_string_literal: true

require_relative "field_join"

class ReceiverFlow < FieldJoin
  FALSEY = %w[nil false].freeze

  def field?(node)
    node.is_a?(Prism::InstanceVariableReadNode) && node.name == @name
  end

  def split(node, values)
    return [values - FALSEY, values & FALSEY] if @guards && field?(node)
    if @guards && node.is_a?(Prism::CallNode) && field?(node.receiver) &&
       !node.safe_navigation? && !node.block && !node.arguments && %i[! nil?].include?(node.name)
      record(node, values)
      choices = node.name == :! ? FALSEY : ["nil"]
      return [values & choices, values - choices]
    end
    if node.is_a?(Prism::OrNode)
      yes, no = split(node.left, values)
      right, rest = split(node.right, no)
      return [yes | right, rest]
    elsif node.is_a?(Prism::AndNode)
      yes, no = split(node.left, values)
      right, rest = split(node.right, yes)
      return [right, no | rest]
    end
    state = walk(node, values)
    [state, state]
  end

  def record(node, values)
    @seen[node] = @seen.fetch(node, []) | values
  end

  def literal(node)
    case node
    when Prism::ArrayNode then "::Array"
    when Prism::HashNode then "::Hash"
    when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
    when Prism::SymbolNode then "::Symbol"
    when Prism::IntegerNode then "::Integer"
    when Prism::NilNode then "nil"
    when Prism::TrueNode then "true"
    when Prism::FalseNode then "false"
    when Prism::CallNode
      return unless @constructors
      dest = @scan.origin(node, @key)
      dest.first if node.name == :new && !node.safe_navigation? && !node.block && dest && dest.last == "initialize"
    end
  end

  def walk(node, values)
    case node
    when nil, Prism::SelfNode, Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode,
         Prism::NilNode, Prism::FalseNode, Prism::TrueNode, Prism::IntegerNode, Prism::StringNode, Prism::SymbolNode
      values
    when Prism::ConstantReadNode, Prism::ConstantPathNode
      @constants || values.empty? ? values : @full
    when Prism::StatementsNode
      node.body.reduce(values) { |state, stmt| walk(stmt, state) }
    when Prism::ElseNode
      walk(node.statements, values)
    when Prism::IfNode, Prism::UnlessNode
      yes, no = split(node.predicate, values)
      if node.is_a?(Prism::UnlessNode)
        walk(node.statements, no) | walk(node.else_clause, yes)
      else
        walk(node.statements, yes) | walk(node.subsequent, no)
      end
    when Prism::AndNode, Prism::OrNode
      split(node, values).reduce(:|)
    when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
      state = walk(node.value, values)
      return state unless node.is_a?(Prism::InstanceVariableWriteNode) && node.name == @name
      label = literal(node.value)
      return [] if state.empty?
      @stores && label && @full.include?(label) ? [label] : @full
    when Prism::ReturnNode
      walk(node.arguments, values)
      []
    when Prism::ArgumentsNode
      node.arguments.reduce(values) { |s, arg| walk(arg, s) }
    when Prism::CallNode
      state = walk(node.receiver, values)
      record(node, state) if field?(node.receiver)
      after = walk(node.arguments, state)
      after |= state if node.safe_navigation?
      return [] if after.empty?
      !node.block && preserves?(node, state) ? after : @full
    else
      values.empty? ? [] : @full
    end
  end

  def preserves?(node, _state)
    @stable == true || (@stable == :same && field?(node.receiver)) ||
      (@stable == :other && !field?(node.receiver))
  end

  def trace(id, constructors: true, stable: false, constants: false, stores: true, guards: true, unknown: false)
    @constructors = constructors
    @constants = constants
    @stable, @stores, @guards = stable, stores, guards
    @full, = nil_check(id, constructors ? :ordinary : :literal, unknown: unknown)
    @seen = {}.compare_by_identity
    sites = calls.fetch(id)
    sites.group_by(&:first).each_value do |list|
      @key, body, call = list.first
      @name = call.receiver.name
      walk(body.body, @full)
    end
    sites.map do |_, _, call|
      f = @seen.fetch(call, @full)
      r = self.class.core.fetch("nil").include?(call.name.to_s) ? f : f - ["nil"]
      [f, r, @seen.key?(call)]
    end
  end

  def report(counts)
    calls.each_key do |id|
      prior = project(id, :prior)
      modes = { guards: { stores: false }, stores: { guards: false }, barrier: {}, calls: { stable: true },
                constants: { constants: true }, same: { stable: :same }, other: { stable: :other },
                stable: { stable: true, constants: true },
                reopen: { stable: true, constants: true, constructors: false } }
      modes.each do |mode, opts|
        rows = trace(id, **opts)
        wide = nil
        rows.each_with_index do |(f, r, visited), i|
          counts[[mode, :visited]] += 1 if visited
          counts[[mode, :narrowed]] += 1 if f.size < prior[i][0].size
          if f.one? && prior[i][0].size > 1
            label = %w[::String ::Hash ::Array ::Integer nil true false].include?(f.first) ? f.first : :named
            counts[[mode, :fresh, label]] += 1
          end
          counts[[mode, :empty_before]] += 1 if f.empty?
          status = if r.empty?
                     :empty
                   elsif f.one?
                     :forward
                   elsif r.one?
                     :extra
                   else
                     :alternative
                   end
          counts[[mode, status]] += 1
          next unless status == :extra
          wide ||= trace(id, **opts, unknown: true)
          counts[[mode, :retained]] += 1 if wide[i][1] == r
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| ReceiverFlow.new(Input.read(root)).report(counts) }
  p counts
end
