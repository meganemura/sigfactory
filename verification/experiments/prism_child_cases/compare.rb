# frozen_string_literal: true

require "prism"

# Read fields independently of both child enumerators.
def child_fields(klass)
  klass.fields.select do |f|
    [Prism::Reflection::NodeField, Prism::Reflection::OptionalNodeField,
     Prism::Reflection::NodeListField].include?(f.class)
  end
end

def check(node, expected)
  actual = node.compact_child_nodes
  return if actual.instance_of?(Array) && actual.size == expected.size &&
            actual.each_index.all? { |i| actual[i].equal?(expected[i]) }

  raise "child order differs for #{node.class}"
end

def walk(root, samples, states)
  queue = [root]
  queue.each do |node|
    samples[node.class] ||= node
    expected = []
    child_fields(node.class).each do |field|
      value = node.public_send(field.name)
      case field
      when Prism::Reflection::OptionalNodeField
        states[[node.class, field.name]][!value.nil?] = true
        expected << value unless value.nil?
      when Prism::Reflection::NodeListField
        states[[node.class, field.name]][!value.empty?] = true
        expected.concat(value)
      else
        expected << value
      end
    end
    check(node, expected)
    queue.concat(expected)
  end
  queue.size
end

# Distinct objects identify field positions. Repeat one child on both
# sides of another to expose sorting, grouping or dropping duplicates.
def variants(node)
  choices = child_fields(node.class).map do |field|
    child = Prism.parse("item").value.statements.body.first
    values = case field
             when Prism::Reflection::OptionalNodeField then [nil, child]
             when Prism::Reflection::NodeListField then [[], [child], [child, node, child]]
             else [child]
             end
    values.map { |value| [field.name, value] }
  end
  choices.reduce([{}]) do |prefixes, options|
    prefixes.flat_map { |args| options.map { |name, value| args.merge(name => value) } }
  end
end

samples = {}
states = Hash.new { |h, key| h[key] = {} }
count = %w[assignments basket omissions].sum do |name|
  parsed = Prism.parse_file(File.join(__dir__, "#{name}.txt"))
  raise "#{name}: #{parsed.errors.map(&:message)}" unless parsed.success?

  walk(parsed.value, samples, states)
end
puts "Valid syntax: #{count} nodes, #{samples.size} classes"
puts "Optional and list fields seen both empty and populated: #{states.values.count { |v| v.size == 2 }}/#{states.size}"

broken = Prism.parse("order =")
raise "expected incomplete assignment" if broken.success?

recovered = samples.dup
walk(broken.value, recovered, Hash.new { |h, key| h[key] = {} })
raise "missing recovery node" unless recovered.key?(Prism::MissingNode) && !samples.key?(Prism::MissingNode)

missing = Prism::Node.subclasses - recovered.keys
raise "add examples for #{missing.join(", ")}" unless missing.empty?

puts "Parser recovery adds #{(recovered.keys - samples.keys).join(", ")}"
copies = recovered.values.sum do |node|
  variants(node).each do |args|
    check(node.copy(**args), args.values.flatten(1).compact)
  end.size
end
puts "Synthetic copies: #{copies} across #{recovered.size} classes"
