# frozen_string_literal: true

# Compare two front ends on the translator's own query population.
require_relative "../../semantics/ivar_checker"
require File.join(ENV.fetch("CHAIN"), "exits")
require_relative "library"

class Flow < Chain::Exits
  include Chain::StatementOrder
  H = %w[H_lib_ivar_frame H_rails_generated H_lib_block_self].freeze
  LIT = { integer_node: "Integer", float_node: "Float", symbol_node: "Symbol",
          true_node: "true", false_node: "false", nil_node: "nil", string_node: "String",
          interpolated_string_node: "String", regular_expression_node: "Regexp" }.freeze
  attr_reader :slots, :read, :answers, :reasons, :exact

  def prepare(text, rich)
    @rich = rich
    @translator = Sigfactory::Semantics::Translator.new(hypotheses: H)
    program = @translator.translate(text)
    plan = Sigfactory::Semantics::IvarChecker.new.build_plan(program, hypotheses: H)
    keys = program.classes.flat_map { |c| c.methods.map { ["::#{c.name}", false, _1.name.to_s] } }.uniq
    @exact = @translator.exact_results
    @anc = {}
    @classes = program.classes.map { "::#{_1.name}" }.to_set
    program.classes.each { |c| @anc["::#{c.name}"] = "::#{c.superclass}" if c.superclass }
    tree = Prism.parse(text).value
    scan(tree)
    @slots = { result: keys.map { method_id(_1) }, field: [], param: [] }
    @read = Set.new
    @parents = {}
    @writes = Hash.new { |h, k| h[k] = [] }
    @actuals = Hash.new { |h, k| h[k] = [] }
    @calls = {}
    @locals = {}
    @inputs = {}
    defs.each do |key, bodies|
      next unless bodies.one?
      body = bodies.first
      nodes = ResponseRoute.nodes(body)
      @locals[key] = nodes.select { _1.class.name.match?(/LocalVariable.*(Write|Target)Node/) }.group_by(&:name)
      @inputs[key] = (body.parameters&.compact_child_nodes || []).filter_map { _1.name if _1.respond_to?(:name) }
      nodes.each do |n|
        n.compact_child_nodes.each { @parents[_1] = n }
        if n.is_a?(Prism::CallNode) && (dest = origin(n, key))
          @actuals[dest] << [key, n]
        elsif !key[1] && n.type.to_s.match?(/instance_variable.*(write|target)/)
          @writes[[key.first, n.name.to_s]] << [key, n]
        end
      end
    end
    defs.each do |key, bodies|
      id = method_id(key)
      if !bodies.one?
        graph.add(id, :return, stop: :duplicate)
        next
      end
      node = bodies.first
      if keys.include?(key)
        @inputs[key].each { |name| bind(key, node.parameters, name) }
      end
      if !rich && !exact.include?([key.first.delete_prefix("::"), key.last])
        graph.add(id, :return, stop: :syntax)
      else
        status = attempt(key, node, id)
        if %i[early rescue].include?(status)
          guard(key, node) if rich
          @read << id if !rich || readable?(node.body)
        else
          graph.add(id, :return, stop: status)
        end
      end
    end
    slots[:result].each { |id| graph.add(id, :return, stop: :identity) unless graph.rows.key?(id) }
    plan.fetch("queries").each do |q|
      id = "v:::#{q['klass']}#{q['ivar']}"
      slots[:field] << id
      stores = plan.fetch("reach").fetch(q["canon"]).uniq.flat_map { @writes[["::#{_1}", q["ivar"]]] }
      graph.add(id, :write, stop: :no_store) if stores.empty?
      ok = !stores.empty?
      stores.each do |key, n|
        if n.is_a?(Prism::InstanceVariableWriteNode) && readable?(n.value)
          edge(id, :write, key, n.value, [:all_stores, :post_state])
        else
          ok = false
          graph.add(id, :write, stop: :store_shape)
        end
      end
      @read << id if ok
    end
    self
  end

  # A direct guarded read, with no intervening write or callback.
  def guard(_key, node)
    tail = node.body.body.last if node.body.is_a?(Prism::StatementsNode)
    return unless tail.is_a?(Prism::IfNode)
    test = tail.predicate
    return unless test.is_a?(Prism::CallNode) && test.name == :=== && test.receiver.is_a?(Prism::ConstantReadNode)
    arg = test.arguments&.arguments&.first
    body = tail.statements&.body
    return unless arg.is_a?(Prism::LocalVariableReadNode) && body&.one? && body.first.is_a?(Prism::LocalVariableReadNode) && body.first.name == arg.name
    id = "e:#{body.first.object_id}"
    graph.rows[id] = []
    graph.add(id, :guard, literal: test.receiver.name.to_s, requires: [:class_identity, :ordinary_case_equality])
  end

  def readable?(n)
    return true unless n
    return @translator.send(:value_exact?, n) unless @rich
    return false if n.is_a?(Prism::CallNode) && n.block
    return false unless Sigfactory::Semantics::Translator::VALUE_EXACT_NODES.include?(n.class) ||
      %i[return_node begin_node rescue_node case_node when_node or_node and_node].include?(n.type)
    n.compact_child_nodes.all? { readable?(_1) }
  end

  def bind(key, params, name)
    id = parameter_id(key, name)
    slots[:param] << id
    pairs = @actuals[key]
    graph.add(id, :argument, stop: :no_caller) if pairs.empty?
    ok = !pairs.empty?
    pairs.each do |caller, call|
      map = Chain::Binding.match(params, call)
      if map.is_a?(Hash) && map[name] && readable?(map[name].last)
        kind, value = map[name]
        edge(id, :argument, kind == :actual ? caller : key, value, [:all_callers, :binding])
      else
        ok = false
        graph.add(id, :argument, stop: :binding)
      end
    end
    @read << id if ok
  end

  def edge(id, kind, key, n, requires = [])
    source = expr(key, n)
    graph.add(id, kind, source: source, requires: requires)
  end

  def expr(key, n)
    id = n ? "e:#{n.object_id}" : "nil"
    return id if graph.rows.key?(id)
    graph.rows[id] = []
    type = n ? LIT[n.type] : "nil"
    if type
      graph.add(id, :literal, literal: type)
      return id
    end
    case n
    when Prism::StatementsNode, Prism::ParenthesesNode, Prism::ElseNode
      child = n.is_a?(Prism::ElseNode) ? n.statements : n.is_a?(Prism::StatementsNode) ? n.body.last : n.body
      edge(id, :copy, key, child)
    when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
      edge(id, :copy, key, n.value)
    when Prism::LocalVariableReadNode
      ws = @locals[key].fetch(n.name, [])
      if @rich && n.depth.zero? && ws.one? && ws.first.is_a?(Prism::LocalVariableWriteNode) && dominates?(ws.first, n)
        edge(id, :local, key, ws.first.value, [:local_identity])
      elsif @rich && n.depth.zero? && ws.empty? && @inputs[key].include?(n.name)
        graph.add(id, :input, source: parameter_id(key, n.name))
      else
        graph.add(id, :unknown, stop: :local)
      end
    when Prism::InstanceVariableReadNode
      graph.add(id, :load, source: field(key, n.name), requires: [:matching_storage, :post_state])
    when Prism::IfNode, Prism::UnlessNode
      edge(id, :join, key, n.statements)
      edge(id, :join, key, n.is_a?(Prism::IfNode) ? n.subsequent : n.else_clause)
    when Prism::CaseNode
      n.conditions.each { edge(id, :join, key, _1.statements) }
      edge(id, :join, key, n.else_clause)
    when Prism::OrNode, Prism::AndNode
      edge(id, n.is_a?(Prism::OrNode) ? :truthy : :falsey, key, n.left)
      edge(id, :join, key, n.right)
    when Prism::CallNode
      if n.block
        graph.add(id, :unknown, stop: :block)
      elsif n.attribute_write?
        edge(id, :setter, key, n.arguments.arguments.last)
      elsif (dest = origin(n, key)) && defs.key?(dest) && n.name != :new
        graph.add(id, :call, source: method_id(dest), requires: [:dispatch])
      elsif n.name == :new && dest && dest.last == "initialize"
        qualified = key.first + dest.first
        target = n.receiver.is_a?(Prism::ConstantReadNode) && @classes.include?(qualified) ? qualified : dest.first
        graph.add(id, :new, literal: target.delete_prefix("::"), requires: [:ordinary_new, :constant_identity])
      else
        @calls[id] = [dest, n.name]
        if dest
          graph.add(id, :library, literal: dest.first)
        else
          edge(id, :library, key, n.receiver)
        end
      end
      graph.add(id, :safe, literal: "nil") if n.safe_navigation?
    else
      graph.add(id, :unknown, stop: :syntax)
    end
    id
  end

  def solve(lib)
    @answers = {}
    @reasons = {}
    graph.rows.each_key { |id| resolve(id, lib, Set.new) }
    self
  end

  def resolve(id, lib, stack)
    return answers[id] if answers.key?(id)
    unless stack.add?(id)
      reasons[id] = Set[:cycle]
      return
    end
    failures = Set.new
    types = Set.new
    edges = graph.rows.fetch(id, [])
    failures << :missing_input if edges.empty?
    edges.each do |e|
      if e.stop
        failures << e.stop
        next
      end
      input = e.literal ? Set[e.literal] : resolve(e.source, lib, stack)
      unless input
        if e.kind == :falsey
          types.merge(%w[nil false])
          next
        end
        failures.merge(reasons.fetch(e.source))
        failures << :receiver if e.kind == :library
        next
      end
      case e.kind
      when :library
        dest, name = @calls.fetch(id)
        input.each do |value|
          owner = dest ? dest.first : "::#{value}"
          result = lib ? lib.lookup(owner, dest && dest[1] || false, name, @anc) : :external
          result.is_a?(Array) ? types.merge(result.first) : failures << result
        end
      when :truthy, :falsey
        full = input.flat_map { _1 == "bool" ? %w[true false] : [_1] }
        types.merge(full.select { %w[nil false].include?(_1) == (e.kind == :falsey) })
      else
        types.merge(input)
      end
    end
    stack.delete(id)
    failures << :opaque if types.intersect?(Set["Object", "BasicObject", "top", "untyped"])
    reasons[id] = failures
    answers[id] = types if failures.empty? && !types.empty?
  end

  def summary
    slots.transform_values do |ids|
      counts = ids.reject { answers[_1] }.map { reasons.fetch(_1).to_a.map(&:to_s).sort.join("+") }.tally
      [ids.size, ids.count { read.include?(_1) }, ids.count { answers[_1] }, counts]
    end
  end
end
