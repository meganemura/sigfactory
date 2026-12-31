# frozen_string_literal: true

require "prism"
require "set"

# Collect single-statement forwarding initializers without running library code.
def shapes
  Dir["lib/**/*.rb"].sort.each do |path|
    parsed = Prism.parse_file(path)
    raise unless parsed.success?

    queue = [parsed.value]
    queue.each do |node|
      queue.concat(node.compact_child_nodes)
      next unless Prism::DefNode === node && node.name == :initialize && !node.receiver
      next unless Prism::StatementsNode === node.body && node.body.body.one?
      next unless Prism::ForwardingSuperNode === node.body.body.first

      params = node.parameters
      next unless params && !params.keywords.empty? && params.compact_child_nodes == params.keywords

      required = params.keywords.grep(Prism::RequiredKeywordParameterNode)
      optional = params.keywords.grep(Prism::OptionalKeywordParameterNode)
      next unless required.size + optional.size == params.keywords.size

      yield required, optional
    end
  end
end

def fallback(node, required)
  case node
  when Prism::NilNode then "nil"
  when Prism::TrueNode then "true"
  when Prism::FalseNode then "false"
  when Prism::ArrayNode then "[]" if node.elements.empty?
  when Prism::HashNode then "{}" if node.elements.empty?
  when Prism::LocalVariableReadNode
    index = required.index { |p| p.name == node.name }
    "r#{index}" if index
  when Prism::CallNode
    "Set.new" if node.slice == "Set.new"
  end
end

# Only generated names and the fixed expressions above enter the fixture.
def fixture(required, defaults)
  args = required.map { |name| "#{name}:" }
  defaults.each_with_index { |value, i| args << "o#{i}: #{value}" }
  keys = required + defaults.each_index.map { |i| :"o#{i}" }
  klass = Data.define(*keys)
  klass.class_eval("def initialize(#{args.join(', ')}) = super")
  klass
end

def tags(klass, given)
  klass.new(**given).to_h.transform_values(&:class)
end

counts = Hash.new(0)
shapes do |required, optional|
  defaults = optional.map { |param| fallback(param.value, required) }
  if defaults.include?(nil)
    counts[:outside] += 1
    next
  end

  fixed = required.each_index.to_h { |i| [:"r#{i}", :pear] }
  supplied = defaults.each_index.to_h { |i| [:"o#{i}", 1] }
  klass = fixture(fixed.keys, defaults)
  low = tags(klass, fixed)
  high = tags(klass, fixed.merge(supplied))
  counts[:methods] += 1
  counts[:fields] += low.size
  counts[:endpoints] += supplied.empty? ? 1 : 2
  supplied.size.succ.times do |n|
    supplied.keys.combination(n) do |chosen|
      args = fixed.merge(supplied.slice(*chosen))
      expected = low.merge(high.slice(*chosen))
      raise unless tags(klass, args) == expected

      counts[:masks] += 1
    end
  end
end
p counts

# Only supplying price while omitting label changes label's type.
shop = Data.define(:price, :label) do
  def initialize(price: "pear", label: price) = super
end
cases = [{}, { price: 1 }, { label: "apple" }, { price: 1, label: "apple" }]
raise unless cases.map { |args| tags(shop, args)[:label] } == [String, Integer, String, String]

# A default can also replace a required input before implicit forwarding.
rewrite = Data.define(:price, :label) do
  def initialize(price:, label: (price = "pear")) = super
end
raise unless rewrite.new(price: 1).price == "pear"
raise unless [nil, false].all? { |v| rewrite.new(price: 1, label: v).price == 1 }
