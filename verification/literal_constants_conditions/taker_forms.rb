# Asks the pure rule about ways to reach a writer of a constant where neither
# the constant's name nor the writer's name is spelled.
require "sigfactory/literal_constants"
L = Sigfactory::LiteralConstants
M = "class Hole\n  KEPT = 90\n  def self.kept = KEPT\nend\n"
W = 'w = Module.instance_methods.grep(/onst_s/).first; n = Hole.constants.first'
forms = {
  "control" => "class X\nend",
  "control: send with arguments" => "#{W}\nHole.send(w, n, :late)",
  "__send__" => "#{W}\nHole.__send__(w, n, :late)",
  "public_send" => "#{W}\nHole.public_send(w, n, :late)",
  "instance_method.bind_call" => "#{W}\nModule.instance_method(w).bind_call(Hole, n, :late)",
  "public_instance_method.bind" => "#{W}\nModule.public_instance_method(w).bind(Hole).call(n, :late)",
  "public_method" => "#{W}\nHole.public_method(w).call(n, :late)",
  "singleton_class.instance_method" => "#{W}\nHole.singleton_class.instance_method(w).bind_call(Hole, n, :late)",
  "methods mapped to objects" => "n = Hole.constants.first\nHole.methods.map { Hole.method(_1) }.find { _1.name.end_with?('nst_set') }.call(n, :late)",
  "instance_methods mapped" => "n = Hole.constants.first\nModule.instance_methods.map { Module.instance_method(_1) }.find { _1.name.end_with?('nst_set') }.bind_call(Hole, n, :late)",
  "ObjectSpace methods" => "n = Hole.constants.first\nObjectSpace.each_object(UnboundMethod).find { _1.name.end_with?('nst_set') }&.bind_call(Hole, n, :late)",
  "alias keyword, computed" => "n = Hole.constants.first\nclass Module; alias_name = :put; alias :\"#{'p'}ut\" :\"#{'const'}_#{'set'}\"; end\nHole.put(n, :late)",
  "define_method from a method object" => "#{W}\nclass Hole; end\nHole.singleton_class.define_method(:put, Module.instance_method(w))\nHole.put(Hole.constants.first, :late)",
  "tap with a symbol proc" => "#{W}\n[[n, :late]].each { |a| Hole.then(&w.to_proc.curry(3)).call(*a) }",
  "Struct named by a computed string" => "Struct.new(\"kept\".upcase, :a)",
  "require of a computed path" => "require File.join(Dir.pwd, ENV.fetch('X'))",
  "require_relative of a computed path" => "require_relative ENV.fetch('X')",
  "instance_variable_get then call" => "#{W}\n@m = Hole.method(:then)\nHole.then { _1.itself }.instance_exec(w, n) { |a, b| itself.method(a).call(b, :late) }",
  "Kernel#public_send through a splat" => "#{W}\nargs = [w, n, :late]\nHole.public_send(*args)",
  "send with a splat alone" => "#{W}\nargs = [w, n, :late]\nHole.send(*args)",
  "method reference by respond_to hook" => "#{W}\nObject.instance_method(:public_send).bind_call(Hole, w, n, :late)",
}
forms.each do |label, text|
  r = L.types({ "app/models/hole.rb" => M, "app/models/x.rb" => text }, [], [])
  puts "#{r.key?("Hole::KEPT") ? "KEPT" : "none"}  #{label}"
end
