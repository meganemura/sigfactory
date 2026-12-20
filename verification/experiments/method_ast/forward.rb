# frozen_string_literal: true

require_relative "source_lookup"

# Project one expression per body. A terminal array exposes the exact
# positional values bound by that method, in declaration order.
class Forwarding
  Frame = Data.define(:arity, :action, :indices, :defaults, :keywords, :named)
  Reference = Data.define(:name, :index)
  REQUIRED = :required
  Unsupported = SourceLookup::Unsupported

  attr_reader :lookup, :inputs, :frames, :keywords

  def initialize(source, target, selector, inputs, keywords = {})
    unless keywords.keys.all?(Symbol) && (inputs + keywords.values).all? { _1.nil? || (_1.is_a?(Integer) && _1 >= 0) }
      raise Unsupported, "expected symbol keys and nil or nonnegative integer tokens"
    end
    @inputs = inputs.dup.freeze
    @keywords = keywords.dup.freeze
    @lookup = SourceLookup.read(source, target, selector)
    @frames = lookup.prefix.filter_map { project(_1.definition) if _1.definition }.freeze
  end

  def reusable?(fresh)
    inputs == fresh.inputs && keywords == fresh.keywords && frames == fresh.frames && lookup.reusable?(fresh.lookup)
  end

  def outcome
    values = inputs
    named = keywords
    frames.each do |frame|
      if frame.keywords.empty? && !named.empty?
        raise Unsupported, "implicit keyword-to-hash conversion"
      end
      unless values.length.between?(frame.arity, frame.arity + frame.defaults.size)
        return [:arity_error, frame.arity, values.length] if frame.defaults.empty?
        return [:arity_error, frame.arity..(frame.arity + frame.defaults.size), values.length]
      end
      return [:missing_keyword] if frame.keywords.any? { |k, d| d == REQUIRED && !named.key?(k) }
      return [:unknown_keyword] unless (named.keys - frame.keywords.keys).empty?
      values = values.dup
      frame.defaults.drop(values.size - frame.arity).each do |expr|
        values << evaluate(expr, values)
      end
      locals = values.dup
      bound = {}
      frame.keywords.each do |key, expr|
        bound[key] = named.fetch(key) { evaluate(expr, locals) }
        locals << bound.fetch(key)
      end
      named = bound
      case frame.action
      when :finish then return [:returned, locals]
      when :explicit
        values = frame.indices.map { locals.fetch(_1) }
        named = frame.named.transform_values { locals.fetch(_1) }
      end
    end
    [:missing]
  end

  private

  def project(source)
    parsed = Prism.parse(source)
    node = parsed.value.statements.body.first
    unless parsed.success? && node.is_a?(Prism::DefNode) && node.body.is_a?(Prism::StatementsNode) &&
           node.body.body.one?
      raise Unsupported, "expected a single expression"
    end
    params = node.parameters
    if params && (params.rest || params.keyword_rest || params.block || params.posts.any? ||
                  !params.requireds.all?(Prism::RequiredParameterNode))
      raise Unsupported, "unsupported parameter shape"
    end
    required = params ? params.requireds.map(&:name) : []
    optional = params ? params.optionals : []
    names = required.dup
    defaults = optional.map do |param|
      expr = default_expr(param.value, names)
      names << param.name
      expr
    end.freeze
    keys = (params ? params.keywords : []).to_h do |kw|
      expr = kw.is_a?(Prism::RequiredKeywordParameterNode) ? REQUIRED : default_expr(kw.value, names)
      names << kw.name
      [kw.name, expr]
    end.freeze
    frame = ->(action, indices = [], named = {}) do
      Frame.new(required.size, action, indices.freeze, defaults, keys, named.freeze)
    end
    raise Unsupported, "duplicate argument name" unless names.uniq == names
    expr = node.body.body.first
    case expr
    when Prism::ForwardingSuperNode, Prism::SuperNode
      raise Unsupported, "block" if expr.block
      return frame.call(:forward) if expr.is_a?(Prism::ForwardingSuperNode)
      args = (expr.arguments&.arguments || []).dup
      named = {}
      if args.last.is_a?(Prism::KeywordHashNode)
        args.pop.elements.each do |pair|
          unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
            raise Unsupported, "expected literal keyword"
          end
          key = pair.key.unescaped.to_sym
          raise Unsupported, "duplicate keyword" if named.key?(key)
          value = pair.value.is_a?(Prism::ImplicitNode) ? pair.value.value : pair.value
          named[key] = positions([value], names).first
        end
      end
      frame.call(:explicit, positions(args, names), named)
    when Prism::ArrayNode
      raise Unsupported, "expected ordered argument array" unless positions(expr.elements, names) == names.each_index.to_a
      frame.call(:finish)
    else
      raise Unsupported, "expected super or an argument array"
    end
  end

  def evaluate(expr, locals)
    expr.is_a?(Reference) ? locals.fetch(expr.index) : expr
  end

  def default_expr(node, names)
    if node.is_a?(Prism::LocalVariableReadNode) && (i = names.index(node.name))
      return Reference.new(node.name, i)
    end
    return nil if node.is_a?(Prism::NilNode)
    return node.value if node.is_a?(Prism::IntegerNode) && node.value >= 0
    raise Unsupported, "expected nil, nonnegative integer or earlier parameter"
  end

  def positions(nodes, names)
    nodes.map do |node|
      index = names.index(node.name) if node.is_a?(Prism::LocalVariableReadNode)
      raise Unsupported, "expected parameter read" unless index
      index
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "json"
  abort "Usage: ruby forward.rb FILE CLASS SELECTOR [TOKEN ...]" if ARGV.size < 3
  file, target, selector = ARGV.shift(3)
  model = Forwarding.new(File.read(file), target, selector, ARGV.map { Integer(_1) })
  puts JSON.pretty_generate(outcome: model.outcome, dependencies: model.lookup.prefix.map(&:owner))
end
