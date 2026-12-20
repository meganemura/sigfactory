# frozen_string_literal: true

require_relative "source_lookup"

# Project one expression per body. A terminal array exposes the exact
# positional values bound by that method, in declaration order.
class Forwarding
  Frame = Data.define(:arity, :action, :indices)
  Unsupported = SourceLookup::Unsupported

  attr_reader :lookup, :inputs, :frames

  def initialize(source, target, selector, inputs)
    raise Unsupported, "expected nonnegative integer tokens" unless inputs.all? { _1.is_a?(Integer) && _1 >= 0 }
    @inputs = inputs.dup.freeze
    @lookup = SourceLookup.read(source, target, selector)
    @frames = lookup.prefix.filter_map { project(_1.definition) if _1.definition }.freeze
  end

  def reusable?(fresh)
    inputs == fresh.inputs && frames == fresh.frames && lookup.reusable?(fresh.lookup)
  end

  def outcome
    values = inputs
    frames.each do |frame|
      return [:arity_error, frame.arity, values.length] unless frame.arity == values.length
      case frame.action
      when :finish then return [:returned, values]
      when :explicit then values = frame.indices.map { values.fetch(_1) }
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
    if params && !params.compact_child_nodes.all? { _1.is_a?(Prism::RequiredParameterNode) }
      raise Unsupported, "expected required positional arguments"
    end
    names = params ? params.requireds.map(&:name) : []
    raise Unsupported, "duplicate argument name" unless names.uniq == names
    expr = node.body.body.first
    case expr
    when Prism::ForwardingSuperNode, Prism::SuperNode
      raise Unsupported, "block" if expr.block
      return Frame.new(names.size, :forward, nil) if expr.is_a?(Prism::ForwardingSuperNode)
      indices = positions(expr.arguments&.arguments || [], names)
      Frame.new(names.size, :explicit, indices.freeze)
    when Prism::ArrayNode
      raise Unsupported, "expected ordered argument array" unless positions(expr.elements, names) == names.each_index.to_a
      Frame.new(names.size, :finish, nil)
    else
      raise Unsupported, "expected super or an argument array"
    end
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
