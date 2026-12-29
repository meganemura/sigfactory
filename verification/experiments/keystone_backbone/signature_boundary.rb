# frozen_string_literal: true

require_relative "capture_boundary"

class SignatureBoundary < CaptureBoundary
  def initialize(source)
    super
    @named = ResponseRoute.nodes(Prism.parse(source).value).grep(Prism::CallNode).group_by { |n| n.name.to_s }
    @incoming = Hash.new { |h, k| h[k] = [] }
    @contexts = {}.compare_by_identity
    @trace.defs.each do |key, bodies|
      next unless bodies.one?
      writes = ResponseRoute.nodes(bodies.first).filter_map { |n| n.name if n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }
      ResponseRoute.nodes(bodies.first).grep(Prism::CallNode).each do |call|
        @contexts[call] = [key, writes]
        dest = @trace.origin(call, key)
        @incoming[dest] << call if dest
      end
    end
  end

  def bind(params, name, call)
    args = (call.arguments&.arguments || []).dup
    return [:unknown] if params.rest || !params.posts.empty? || args.any? { |a| a.is_a?(Prism::SplatNode) || a.is_a?(Prism::ForwardingArgumentsNode) }
    keywords = {}
    if args.last.is_a?(Prism::KeywordHashNode)
      return [:unknown] if params.keywords.empty?
      args.pop.elements.each do |a|
        return [:unknown] unless a.is_a?(Prism::AssocNode) && a.key.is_a?(Prism::SymbolNode)
        keywords[a.key.unescaped.to_sym] = a.value
      end
    end
    positional = params.requireds + params.optionals
    param = params.keywords.find { |n| n.name == name }
    if param
      value = keywords[name]
    else
      index = positional.index { |n| n.respond_to?(:name) && n.name == name }
      return [:unknown] unless index
      param = positional[index]
      value = args[index]
    end
    return [:explicit, value] if value
    return [:default, param.value] if param.respond_to?(:value)
    [:unknown]
  end

  def literal(node)
    { integer_node: "::Integer", string_node: "::String", symbol_node: "::Symbol",
      array_node: "::Array", hash_node: "::Hash", true_node: "true", false_node: "false",
      nil_node: "nil" }[node&.type]
  end

  def bounds(call, kind, node)
    return [literal(node)] if literal(node)
    return unless kind == :explicit
    key, writes = @contexts.fetch(call)
    id = case node
         when Prism::InstanceVariableReadNode
           @trace.field(key, node.name) unless key[1]
         when Prism::LocalVariableReadNode
           @trace.parameter_id(key, node.name) if node.depth.zero? && !writes.include?(node.name)
         when Prism::CallNode
           dest = @trace.origin(node, key)
           @trace.method_id(dest) if dest && node.name != :new && !node.block && !node.safe_navigation? && !node.attribute_write?
         end
    @finite[id]
  end

  def audit(c)
    f = models(:none, wide: true)
    req = demands(:all)
    @ids.each do |id|
      next if req[id].empty? || !f[id].include?(:other1) || blockers(id) != [:local_binding]
      reads = origins(id)
      next unless reads.all? { |r| @untouched.key?(r) } ||
                  reads.all? { |r| @capture[r]&.first.to_s.end_with?("_parameter_node") }
      c[:sites] += 1
      groups = reads.map do |r|
        key = @binding_keys.fetch(r)
        params = @trace.defs.fetch(key).first.parameters
        @incoming[key].map do |call|
          kind, node = bind(params, r.name, call)
          [kind, node, bounds(call, kind, node)]
        end
      end
      if groups.any?(&:empty?)
        c[:missing] += 1
        c[:named] += 1 if reads.all? do |r|
          name = @binding_keys.fetch(r).last
          @named.key?(name) || (name == "initialize" && @named.key?("new"))
        end
        next
      end
      pairs = groups.flatten(1)
      kinds = pairs.map(&:first).uniq
      c[:unknown] += 1 if kinds.include?(:unknown)
      c[:default_literal] += 1 if pairs.any? { |kind, n| kind == :default && literal(n) }
      c[:explicit_literal] += 1 if pairs.any? { |kind, n| kind == :explicit && literal(n) }
      c[kinds.one? ? kinds.first : :mixed] += 1
      c[:has_default] += 1 if kinds.include?(:default)
      c[:has_explicit] += 1 if kinds.include?(:explicit)
      c[:all_forward] += 1 if pairs.all? { |p| p.last }
      c[:some_forward] += 1 if pairs.any? { |p| p.last }
      labels = pairs.map { |_, node| literal(node) }
      c[:some] += 1 if labels.any?
      next if labels.include?(nil)
      c[:bounded_inputs] += 1
      c[:multiple] += 1 if labels.uniq.size > 1
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| SignatureBoundary.new(Input.read(root)).audit(counts) }
  p counts
end
