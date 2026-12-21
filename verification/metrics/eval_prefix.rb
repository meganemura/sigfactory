# frozen_string_literal: true

require "prism"

# Inspect one template without evaluating application code.
def nodes(text)
  parsed = Prism.parse(text)
  abort "invalid source" unless parsed.success?
  queue = [parsed.value]
  queue.each { |n| queue.concat(n.compact_child_nodes) }
end

source = nodes(File.read(ARGV.fetch(0)))
calls = source.grep(Prism::CallNode).select { |n| n.name == :class_eval }
abort unless calls.one?
template = calls.first.arguments.arguments.first
abort unless template.is_a?(Prism::InterpolatedStringNode)
name = ARGV.fetch(1)
abort "unsupported identifier" unless /\A[a-z][a-z0-9_]*\z/.match?(name)
expanded = template.parts.map do |part|
  next part.unescaped if part.is_a?(Prism::StringNode)

  abort unless part.is_a?(Prism::EmbeddedStatementsNode)
  body = part.statements.body
  abort unless body.one? && body.first.is_a?(Prism::LocalVariableReadNode) && body.first.name == :name
  name
end.join
tree = nodes(expanded)
defs = tree.first.statements.body
abort unless defs.all? { |n| n.is_a?(Prism::DefNode) && !n.receiver }
p definitions: defs.size, holes: template.parts.grep(Prism::EmbeddedStatementsNode).size,
  ivar_nodes: tree.count { |n| n.type.to_s.start_with?("instance_variable_") },
  deferred_calls: tree.grep(Prism::CallNode).size

# Synthetic controls only. An inherited hook can write and then abort.
parent = Class.new do
  def self.method_added(name)
    @seen ||= []
    @seen << name
    raise "stop" if name == :second
  end
end
child = Class.new(parent)
begin
  child.class_eval("def first; deferred; end; def second; end; def third; end")
  abort "expected hook exception"
rescue RuntimeError => e
  raise unless e.message == "stop"
end
raise unless child.instance_variable_get(:@seen) == %i[first second]
raise unless child.instance_methods(false).sort == %i[first second]
