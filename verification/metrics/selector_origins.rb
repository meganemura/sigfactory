# frozen_string_literal: true

require "prism"

# Candidate origins only. A matching binder does not rule out mutation,
# rebinding through reflection or writes in a captured scope.
def origin(read, parents)
  frames = parents.reverse.select { |n| %i[block_node lambda_node def_node].include?(n.type) }
  frame = frames[read.depth]
  return :unknown unless frame
  params = frame.parameters
  params = params.parameters if params.is_a?(Prism::BlockParametersNode)
  return :unknown unless params.is_a?(Prism::ParametersNode)
  param = params.compact_child_nodes.find { |n| n.respond_to?(:name) && n.name == read.name }
  return :unknown unless param
  stack = [frame]
  until stack.empty?
    node = stack.pop
    stack.concat(node.compact_child_nodes)
    next unless node.respond_to?(:name) && node.name == read.name
    next if node.equal?(param) || node.is_a?(Prism::LocalVariableReadNode)
    return :ambiguous_or_written
  end
  if frame.is_a?(Prism::BlockNode)
    sender = parents[parents.index(frame) - 1]
    return :each_parameter if sender.is_a?(Prism::CallNode) && sender.name == :each && sender.block.equal?(frame)
    return :block_parameter
  end
  return :unknown unless frame.is_a?(Prism::DefNode)
  case param
  when Prism::RequiredParameterNode then :required
  when Prism::RequiredKeywordParameterNode then :keyword
  else :unknown
  end
end

def origins(source)
  tree = Prism.parse(source)
  raise "invalid input" unless tree.success?
  results = []
  stack = [[tree.value, []]]
  until stack.empty?
    node, parents = stack.pop
    node.compact_child_nodes.each { |child| stack << [child, parents + [node]] }
    next unless node.is_a?(Prism::CallNode) && %i[send __send__].include?(node.name)
    arg = node.arguments&.arguments&.first
    next unless arg.is_a?(Prism::LocalVariableReadNode)
    results << origin(arg, parents)
  end
  results
end

{
  "xs.each { |n| obj.send(n) }" => :each_parameter,
  "def f(n); xs.each { obj.send(n) }; end" => :required,
  "def f(n:); xs.each { obj.send(n) }; end" => :keyword,
  "def f(n); n = :last if flag; obj.send(n); end" => :ambiguous_or_written,
  "def f(n); xs.each { |n| obj.send(n) }; end" => :each_parameter,
  "n = :first; obj.send(n)" => :unknown
}.each { |src, expected| raise "origin mismatch" unless origins(src) == [expected] }

ARGV.each_with_index do |root, i|
  files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
  raise "empty manifest" if files.empty?
  puts "Corpus #{i}: #{files.flat_map { |file| origins(File.read(file)) }.tally}"
end
