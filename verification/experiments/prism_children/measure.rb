# frozen_string_literal: true

require "prism"

# Predict the two builder forms from the declared child fields. Deliberately
# reject unfamiliar spellings so that changes to the generator get reviewed.
def builder(fields)
  if fields.any? { |f| f.instance_of?(Prism::Reflection::OptionalNodeField) }
    steps = fields.map do |f|
      case f
      when Prism::Reflection::OptionalNodeField then "compact << #{f.name} if #{f.name}"
      when Prism::Reflection::NodeListField then "compact.concat(#{f.name})"
      else "compact << #{f.name}"
      end
    end
    ["compact = []", *steps, "compact"]
  else
    items = fields.map { |f| f.instance_of?(Prism::Reflection::NodeListField) ? "*#{f.name}" : f.name.to_s }
    ["[#{items.join(", ")}]"]
  end
end

def definitions(file)
  parsed = Prism.parse_file(file)
  raise file unless parsed.success?

  found = {}
  queue = [parsed.value]
  queue.each do |n|
    queue.concat(n.child_nodes.compact)
    found[n.location.start_line] = n if n.is_a?(Prism::DefNode)
  end
  found
end

sources = {}
forms = Hash.new(0)
kinds = [Prism::Reflection::NodeField, Prism::Reflection::OptionalNodeField, Prism::Reflection::NodeListField]
classes = Prism::Node.subclasses
raise "no node classes" if classes.empty?

classes.each do |klass|
  method = klass.instance_method(:compact_child_nodes)
  file, line = method.source_location
  node = (sources[file] ||= definitions(file)).fetch(line)
  fields = klass.fields.select { |f| kinds.include?(f.class) }
  expected = builder(fields)
  unless method.owner == klass && method.parameters.empty? && node.name == :compact_child_nodes &&
         node.body.body.map(&:slice) == expected
    raise "review #{klass}#compact_child_nodes"
  end

  forms[expected.one? ? :literal : :append] += 1
end
puts "Source builders: #{forms.sort.to_h}"

# Traverse with child_nodes, so an omitted subtree cannot escape comparison.
seen = Hash.new(0)
files = Dir[File.expand_path("../../../lib/**/*.rb", __dir__)]
raise "no input files" if files.empty?

edges = 0
files.each do |file|
  parsed = Prism.parse_file(file)
  raise file unless parsed.success?

  queue = [parsed.value]
  queue.each do |node|
    expected = node.child_nodes.compact
    actual = node.compact_child_nodes
    unless actual.instance_of?(Array) && actual.size == expected.size &&
           actual.each_index.all? { |i| actual[i].equal?(expected[i]) }
      raise "child sequence differs for #{node.class}"
    end

    seen[node.class] += 1
    edges += actual.size
    queue.concat(expected)
  end
end
raise "unexpected node class" unless (seen.keys - classes).empty?
raise "unexpected edge count" unless edges == seen.values.sum - files.size

puts "#{files.size} files, #{seen.size}/#{classes.size} classes, #{seen.values.sum} nodes, #{edges} child positions"
