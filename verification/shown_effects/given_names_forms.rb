# frozen_string_literal: true

# What `GivenNames#of` answers for the parameter of a class method, beside
# the names the method gets when the same text runs. A row marked MISS is a
# text where the rule answers a list and Ruby runs the method with a name
# that is not on it. Each such text reaches the class by a way the proof in
# verification/lean/ShownEffects.lean asks a rule to close: as `self` of a
# def on something the class is an instance of, by a lookup, or from a hook.
#
# Run from a checkout that has the rule:
#   bundle exec ruby -Ilib PATH/given_names_forms.rb
require "prism"
require "open3"
require "rbconfig"
require "sigfactory/given_names"

HEAD = <<~RUBY
  class Loader
    def self.load(records, direction)
      ($seen ||= []) << direction
      records.public_send(direction)
    end
  %s
  end
  Loader.load([3, 4], :first)
RUBY

FORMS = {
  "control" => ["", ""],
  "implicit itself" => ["  def self.me = itself", 'Loader.me.public_send("lo" + "ad", [3, 4], :sum)'],
  "implicit send in a class method" => ["  def self.run(name) = public_send(name, [3, 4], :sum)", 'Loader.run("lo" + "ad")'],
  "implicit method()" => ["  def self.handle = method(:load)", "Loader.handle.call([3, 4], :sum)"],
  "def on Module" => ["", %(class Module; def relay(name, *args) = public_send(name, *args); end\nLoader.relay("lo" + "ad", [3, 4], :sum))],
  "def at the top, called in the class" => ["", %(def relay(name, *args) = public_send(name, *args)\nclass Loader; relay("lo" + "ad", [3, 4], :sum); end)],
  "class of an object" => ["", 'Loader.new.class.public_send("lo" + "ad", [3, 4], :sum)'],
  "Module.nesting" => ['  def self.again = Module.nesting.first.public_send("lo" + "ad", [3, 4], :sum)', "Loader.again"],
  "receiver of a rescued error" => ["", %(begin\n  Loader.nope\nrescue NoMethodError => e\n  e.receiver.public_send("lo" + "ad", [3, 4], :sum)\nend)],
  "ancestors.first" => ["", 'Loader.ancestors.first.public_send("lo" + "ad", [3, 4], :sum)'],
  "define_singleton_method block" => ["", %(Loader.define_singleton_method(:me) { self }\nLoader.me.public_send("lo" + "ad", [3, 4], :sum))],
  "deprecate_constant returns the class" => ["", 'Loader.deprecate_constant.public_send("lo" + "ad", [3, 4], :sum)'],
  "Marshal.load" => ["", %q(Marshal.load("\x04\bc\vLoader").public_send("lo" + "ad", [3, 4], :sum))],
  "eval of a put-together name" => ["", 'eval("Load" + "er").public_send("lo" + "ad", [3, 4], :sum)'],
  "const_missing on Module" => ["", %(class Module; def const_missing(name) = name == :Go ? public_send("lo" + "ad", [3, 4], :sum) : super; end\nLoader::Go)],
  "singleton_method_added on Object" => ["", %($owner.public_send("lo" + "ad", [3, 4], :sum)), "class Object; def singleton_method_added(name) = ($owner ||= self); end\n"],
  "inherited on Object" => ["", %($made.public_send("lo" + "ad", [3, 4], :sum)), "class Object; def self.inherited(made) = (super; $made ||= made); end\n"],
  "_id2ref" => ["", 'ObjectSpace._id2ref(Loader.object_id).public_send("lo" + "ad", [3, 4], :sum)'],
  "symbol to_proc on the method name" => ["", '[[Loader, [3, 4], :sum]].each { |k, a, d| k.then { _1 }.public_send("lo" + "ad", a, d) }'],
  "a block run with the class as self" => ["", 'Loader.class_exec { public_send("lo" + "ad", [3, 4], :sum) }'],
  "instance method reaches its class" => ["  def go = self.class.public_send(\"lo\" + \"ad\", [3, 4], :sum)", "Loader.new.go"]
}.freeze

FORMS.each do |label, (inside, after, before)|
  text = "#{before}#{format(HEAD, inside)}#{after}\n"
  tree = Prism.parse(text).value
  found = nil
  walk = ->(node) { found = node if node.is_a?(Prism::DefNode) && node.name == :load; node.compact_child_nodes.each(&walk) }
  walk.call(tree)
  answer = Sigfactory::GivenNames.new([tree]).of(found, "Loader", :direction)
  out, err, = Open3.capture3(RbConfig.ruby, "-W0", "-e", "#{text}\nputs $seen.inspect")
  seen = out.lines.last.to_s.strip
  ran = seen.empty? ? "raised: #{err.lines.first.to_s.strip[0, 70]}" : seen
  verdict = answer.nil? ? "none" : (ran == answer.inspect ? "ok" : "MISS")
  puts format("%-5s %-38s rule %-10s ruby %s", verdict, label, answer.inspect, ran)
end
