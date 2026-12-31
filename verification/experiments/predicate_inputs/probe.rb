# frozen_string_literal: true

require "ripper"
require "steep"
require "sigfactory"
require "sigfactory/booted/handed_locals"
require "sigfactory/ends/format_arms"
require "sigfactory/reflect"

# Observe the predicate itself. Its caller may treat nil just like false.
def observe(owner, name, expected)
  results = []
  trace = TracePoint.new(:return) do |event|
    results << event.return_value if event.defined_class == owner && event.method_id == name
  end
  trace.enable { yield }
  return if !results.empty? && results.all? { expected.equal?(_1) }

  raise "#{name} expected #{expected.inspect}, saw #{results.inspect}"
end

locals = Sigfactory::HandedLocals
reflect = Sigfactory::Reflect
templates = reflect.const_get(:PlainTemplates)
arms = Sigfactory::FormatArms
converter = Encoding::Converter.new("UTF-8", "UTF-16")
raise unless (converter == :@ident).nil? && (converter == :format).nil?

[true, false, nil].each do |expected|
  # Keep the matching source for the nil case, replacing one comparison operand.
  match = !expected.equal?(false)
  tree = Ripper.sexp(match ? "render 1" : "other 1")
  tree[1][0][1][0] = converter if expected.nil?
  observe(locals, :render?, expected) { locals.new([tree]) }

  symbol = Ripper.sexp(match ? ":send" : ":other")[1][0][1]
  symbol[1][0] = converter if expected.nil?
  observe(templates.singleton_class, :handed_send?, expected) do
    templates.send(:lookup_moved?, symbol, [])
  end

  command = Ripper.sexp(match ? "send 1" : "other 1")
  command[1][0][1][0] = converter if expected.nil?
  observe(templates.singleton_class, :send_name?, expected) do
    templates.send(:lookup_moved?, command, [])
  end

  call = Ripper.sexp(match ? "turbo_stream.replace 1" : "turbo_stream.other 1")[1][0]
  call[1][1][0] = converter if expected.nil?
  observe(reflect.singleton_class, :stream_action?, expected) { reflect.send(:stream_call?, call) }

  source = match ? "format = nil; format.html" : "format = nil; format.other"
  buffer = Parser::Source::Buffer.new("(example)", 1, source: source)
  node = Steep::Source.new_parser.parse(buffer).children.last
  if expected.nil?
    variable = node.children.first.updated(nil, [converter])
    node = node.updated(nil, [variable, :html])
  end
  observe(arms.singleton_class, :format_call?, expected) do
    arms.send(:arm, node, :format, ->(_) { nil }, ->(_) { false })
  end
end

puts "Five predicates returned true and false on parsed inputs and nil on altered inputs."
