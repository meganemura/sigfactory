# frozen_string_literal: true

# Texts that replace what a library's reader answers under a name the text
# computes, for the rule that such a name counts only where the same text
# spells it. Each case says how much of the name an app's text shows, runs
# in plain Ruby to show that the value changes, and asks
# Workspace#written_variables whether the type goes away.
#
#   bundle exec ruby -Ilib -Itest <this file>     in a checkout of sigfactory
#
# With PREMISE=1 the contract rests on the premise of a library's values, as
# every shipped one whose reader keeps a variable does.

$LOAD_PATH.unshift(File.join(Dir.pwd, "test"), File.join(Dir.pwd, "lib"))
require "test_helper"
require "open3"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"
Minitest.singleton_class.define_method(:run) { |*| true }

C = Sigfactory::Contracts
def member(owner, name, **rest)
  C::Member.new(owner:, name:, gem: "shop", path: "a.rb", shape: "()", type: "() -> ::String", defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil, **rest)
end
CONTRACTS = [C::Contract.new(name: "shop/readers", premises: [], typed: [member("Coupon", "code", reads: "@held", writers: ["customer="])], guards: [], assumed: ENV["PREMISE"] == "1" ? [C::LIBRARY_VALUES] : [])].freeze

LIBRARY = <<~RUBY
  class Coupon
    def initialize = @held = "x"
    def code = @held
    def customer=(value)
      @held = value
    end
  end
RUBY

# name, how the name shows, texts by path. go(coupon) makes the change.
V = "coupon.instance_variable_set"
# The whole name stands in a literal, in the same file or in another.
WHOLE = [
  ["var: list elsewhere", :whole, { "a" => "PAIR = [:@held, 7].freeze", "b" => "def go(coupon) = coupon.instance_variable_set(*PAIR)" }],
  ["var: hash elsewhere", :whole, { "a" => "ALL = { \"@held\" => 7 }.freeze", "b" => "def go(coupon) = ALL.each { |k, v| coupon.instance_variable_set(k, v) }" }],
  ["var: quoted hash key", :whole, { "a" => "ALL = { \"@held\": 7 }.freeze", "b" => "def go(coupon) = ALL.each { |k, v| coupon.instance_variable_set(k, v) }" }],
  ["var: an alias elsewhere", :whole, { "a" => "class Object\n  alias_method :put, :instance_variable_set\nend", "b" => "def go(coupon) = coupon.put(:@held, 7)" }],
  ["var: a constant of the name", :whole, { "a" => "SLOT = \"@held\"", "b" => "def go(coupon) = coupon.instance_variable_set(SLOT, 7)" }],
  ["var: removed", :whole, { "a" => "def go(coupon) = coupon.remove_instance_variable(:@held)" }],
  ["var: removed, name elsewhere", :whole, { "a" => "SLOT = :@held", "b" => "def go(coupon) = coupon.remove_instance_variable(SLOT)" }],
  ["var: read, then the name used", :whole, { "a" => "def go(coupon)\n  coupon.instance_variable_get(slot = :@held)\n  coupon.instance_variable_set(slot, 7)\nend" }],
  ["var: swapped by the set that reads", :whole, { "a" => "def go(coupon) = coupon.instance_variable_set(slot = :@held, coupon.instance_variable_get(slot) + \"7\")" }],
  ["var: a string that is run", :whole, { "a" => "CODE = \"@held = 7\"", "b" => "def go(coupon) = coupon.instance_eval(CODE)" }],
  ["var: a heredoc that is run", :whole, { "a" => "def go(coupon) = coupon.instance_eval(<<~CODE)\n  @held = 7\nCODE" }],
  ["var: attr_writer, list elsewhere", :other, { "a" => "class Coupon\n  attr_writer(*NAMES)\nend\ndef go(coupon) = coupon.held = 7", "b" => "NAMES = %i[held].freeze" }],
  ["def: a literal, block handed", :whole, { "a" => "def go(coupon) = On.it(coupon) { def code = 7 }", "b" => "module On\n  def self.it(on, &block) = on.instance_eval(&block)\nend" }],
  ["def: class_eval of a handed block", :whole, { "a" => "def go(coupon) = On.it(coupon) { define_method(:code) { 7 } }", "b" => "module On\n  def self.it(on, &block) = on.singleton_class.class_eval(&block)\nend" }],
  ["def: a module elsewhere, extended by a variable", :whole, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = On.it(coupon, Odd)", "b" => "module On\n  def self.it(on, mod) = on.extend(mod)\nend" }],
  ["def: a module elsewhere, from a list", :whole, { "a" => "module Odd\n  def code = 7\nend\nMODS = [Odd].freeze", "b" => "def go(coupon) = coupon.extend(*MODS)" }],
  ["def: included in the singleton", :whole, { "a" => "module Odd\n  def code = 7\nend\nMODS = [Odd].freeze", "b" => "def go(coupon) = MODS.each { |mod| coupon.singleton_class.prepend(mod) }" }],
  ["def: a module by its string", :whole, { "a" => "module Odd\n  def code = 7\nend", "b" => "def go(coupon) = coupon.extend(Object.const_get(\"Odd\"))" }],
  ["def: a definer's alias elsewhere", :whole, { "a" => "class Object\n  alias_method :dsm, :define_singleton_method\nend", "b" => "def go(coupon) = coupon.dsm(:code) { 7 }" }],
  ["def: a definer's method object", :whole, { "a" => "def go(coupon) = coupon.method(:define_singleton_method).call(:code) { 7 }" }],
  ["def: a packed selector", :whole, { "a" => "def go(coupon) = coupon.send(*[:define_singleton_method, :code]) { 7 }" }],
  ["def: a packed selector elsewhere", :other, { "a" => "CALL = %i[define_singleton_method code].freeze", "b" => "def go(coupon) = coupon.send(*CALL) { 7 }" }],
  ["def: a wrapper, literal at the call", :other, { "a" => "def go(coupon) = coupon.stub(:code, 7)", "b" => "class Object\n  def stub(name, value) = define_singleton_method(name) { value }\nend" }],
  ["def: a wrapper in the same file", :same, { "a" => "class Object\n  def stub(name, value) = define_singleton_method(name) { value }\nend\ndef go(coupon) = coupon.stub(:code, 7)" }],
  ["def: a copied module method", :whole, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = coupon.define_singleton_method(:code, Odd.instance_method(:code).bind(coupon))" }],
  ["def: a string that is run elsewhere", :whole, { "a" => "CODE = \"def code = 7\"", "b" => "def go(coupon) = coupon.instance_eval(CODE)" }],
  ["def: a heredoc of defs", :same, { "a" => "def go(coupon)\n  %w[code].each do |n|\n    coupon.singleton_class.class_eval <<~CODE\n      def \#{n}\n        7\n      end\n    CODE\n  end\nend" }],
  ["def: attr_reader, literal", :whole, { "a" => "def go(coupon) = coupon.singleton_class.attr_reader(:code)" }],
  ["def: attr_reader, sent", :whole, { "a" => "def go(coupon) = coupon.singleton_class.send(:attr_reader, :code)" }],
  ["def: undef, literal", :whole, { "a" => "def go(coupon) = coupon.singleton_class.undef_method(:code)" }],
  ["def: alias, literal", :whole, { "a" => "def go(coupon) = coupon.singleton_class.alias_method(:code, :object_id)" }],
  ["def: delegator over a list", :same, { "a" => "require \"forwardable\"\ndef go(coupon) = coupon.singleton_class.extend(Forwardable).then { %i[code].each { |n| coupon.singleton_class.def_delegator(:self, :object_id, n) } }" }],
  ["def: delegator, literal", :whole, { "a" => "require \"forwardable\"\ndef go(coupon)\n  coupon.singleton_class.extend(Forwardable)\n  coupon.singleton_class.def_delegator(:self, :object_id, :code)\nend" }],
  ["send: a writer, literal elsewhere", :whole, { "a" => "NAME = :customer=", "b" => "def go(coupon) = coupon.public_send(NAME, 7)" }],
  ["send: a writer's stem elsewhere", :other, { "a" => "NAME = :customer", "b" => "def go(coupon) = coupon.public_send(\"\#{NAME}=\", 7)" }],
  ["send: extend, literal elsewhere", :other, { "a" => "module Odd\n  def code = 7\nend\nHOW = :extend", "b" => "def go(coupon) = coupon.public_send(HOW, Odd)" }],
  ["send: extend, literal", :whole, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = coupon.public_send(:extend, Odd)" }],
  ["send: extend_object", :whole, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = Odd.send(:extend_object, coupon)" }]
].freeze

FORMS = [
  ["ivar: a literal", :whole, { "a" => "def go(coupon) = #{V}(:@held, 7)" }],
  ["ivar: %i in the file", :same, { "a" => "def go(coupon) = %i[held].each { #{V}(\"@\#{_1}\", 7) }" }],
  ["ivar: %w split over words", :same, { "a" => "def go(coupon) = #{V}(\"@\" + \"held\", 7)" }],
  ["ivar: a hash key", :same, { "a" => "def go(coupon) = { held: 7 }.each { |k, v| #{V}(\"@\#{k}\", v) }" }],
  ["ivar: a keyword of the call", :same, { "a" => "def set(coupon, **o) = o.each { |k, v| #{V}(\"@\#{k}\", v) }\ndef go(coupon) = set(coupon, held: 7)" }],
  ["ivar: a method name of the file", :same, { "a" => "class Src\n  def held = 7\nend\ndef go(coupon) = Src.instance_methods(false).each { #{V}(\"@\#{_1}\", 7) }" }],
  ["ivar: a Struct's member", :same, { "a" => "Src = Struct.new(:held)\ndef go(coupon) = Src.new(7).each_pair { |k, v| #{V}(\"@\#{k}\", v) }" }],
  ["ivar: a Data's member", :same, { "a" => "Src = Data.define(:held)\ndef go(coupon) = Src.new(held: 7).to_h.each { |k, v| #{V}(\"@\#{k}\", v) }" }],
  ["ivar: a parameter's name", :same, { "a" => "def src(held:) = nil\ndef go(coupon) = method(:src).parameters.each { |_, k| #{V}(\"@\#{k}\", 7) }" }],
  ["ivar: a local's name", :same, { "a" => "def go(coupon)\n  held = 7\n  b = binding\n  local_variables.each { |k| #{V}(\"@\#{k}\", 7) if k != :coupon && k != :b }\nend" }],
  ["ivar: an own variable copied", :same, { "a" => "class Src\n  def initialize = @held = 7\n  def copy(coupon) = instance_variables.each { #{V}(_1, instance_variable_get(_1)) }\nend\ndef go(coupon) = Src.new.copy(coupon)" }],
  ["ivar: a class's name, downcased", :same, { "a" => "class Held; end\ndef go(coupon) = #{V}(\"@\#{Held.name.downcase}\", 7)" }],
  ["ivar: a constant's name", :same, { "a" => "module Src\n  HELD = 7\nend\ndef go(coupon) = Src.constants.each { #{V}(\"@\#{_1.downcase}\", 7) }" }],
  ["ivar: a string, upcased", :same, { "a" => "def go(coupon) = #{V}(\"@\#{\"HELD\".downcase}\", 7)" }],
  ["ivar: two parts", :same, { "a" => "def go(coupon) = %w[he].each { |a| #{V}(\"@\#{a}ld\", 7) }" }],
  ["ivar: two parts, added", :same, { "a" => "def go(coupon) = #{V}(\"@he\" + \"ld\", 7)" }],
  ["ivar: two parts, joined", :same, { "a" => "def go(coupon) = #{V}([\"@he\", \"ld\"].join, 7)" }],
  ["ivar: two parts, appended", :same, { "a" => "def go(coupon)\n  name = +\"@he\"\n  name << \"ld\"\n  #{V}(name, 7)\nend" }],
  ["ivar: format", :same, { "a" => "def go(coupon) = #{V}(format(\"@%s\", \"held\"), 7)" }],
  ["ivar: format with a part", :same, { "a" => "def go(coupon) = #{V}(format(\"@he%s\", \"ld\"), 7)" }],
  ["ivar: a word list in one string", :same, { "a" => "def go(coupon) = \"held kept\".split.each { #{V}(\"@\#{_1}\", 7) }" }],
  ["ivar: a name with a sign", :same, { "a" => "def go(coupon) = #{V}(\"@\#{\"held?\".delete(\"?\")}\", 7)" }],
  ["ivar: a writer's name", :same, { "a" => "def go(coupon) = #{V}(\"@\#{:held=.to_s.chomp(\"=\")}\", 7)" }],
  ["ivar: a comment with the name", :none, { "a" => "# held\ndef go(coupon, k = \"held\".freeze.to_s) = nil" }],

  ["two files: a list of names", :other, { "a" => "KEYS = %i[held kept].freeze", "b" => "def go(coupon) = KEYS.each { #{V}(\"@\#{_1}\", 7) }" }],
  ["two files: a list of whole names", :other, { "a" => "KEYS = %i[@held].freeze", "b" => "def go(coupon) = KEYS.each { #{V}(_1, 7) }" }],
  ["two files: the caller's keyword", :other, { "a" => "def go(coupon) = Setter.set(coupon, held: 7)", "b" => "module Setter\n  def self.set(coupon, **o) = o.each { |k, v| #{V}(\"@\#{k}\", v) }\nend" }],
  ["two files: the caller's symbol", :other, { "a" => "def go(coupon) = Setter.set(coupon, :held, 7)", "b" => "module Setter\n  def self.set(coupon, k, v) = #{V}(\"@\#{k}\", v)\nend" }],
  ["two files: a macro of a class body", :other, { "a" => "class Shelf\n  extend Fills\n  fills :held\nend\ndef go(coupon) = Shelf.new.fill(coupon)", "b" => "module Fills\n  def fills(name) = define_method(:fill) { |coupon| #{V}(\"@\#{name}\", 7) }\nend" }],
  ["two files: def by a macro", :other, { "a" => "def go(coupon) = Stub.stub(coupon, :code, 7)", "b" => "module Stub\n  def self.stub(on, name, value) = on.define_singleton_method(name) { value }\nend" }],
  ["two files: a def's name by a hash", :other, { "a" => "def go(coupon) = Stub.stub(coupon, code: 7)", "b" => "module Stub\n  def self.stub(on, all) = all.each { |name, value| on.define_singleton_method(name) { value } }\nend" }],
  ["two files: a string that is run", :other, { "a" => "def go(coupon) = Setter.set(coupon, :held)", "b" => "module Setter\n  def self.set(coupon, k) = coupon.instance_eval(\"@\#{k} = 7\")\nend" }],
  ["two files: a def in a string", :other, { "a" => "def go(coupon) = Setter.set(coupon, :code)", "b" => "module Setter\n  def self.set(coupon, k) = coupon.instance_eval(\"def \#{k} = 7\")\nend" }],
  ["two files: a sent writer", :other, { "a" => "def go(coupon) = Setter.set(coupon, customer: 7)", "b" => "module Setter\n  def self.set(coupon, **o) = o.each { |k, v| coupon.public_send(\"\#{k}=\", v) }\nend" }],
  ["two files: a sent extend", :other, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = Setter.set(coupon, :extend, Odd)", "b" => "module Setter\n  def self.set(coupon, k, v) = coupon.public_send(k, v)\nend" }],

  ["def: a literal", :whole, { "a" => "def go(coupon) = coupon.define_singleton_method(:code) { 7 }" }],
  ["def: a list", :same, { "a" => "def go(coupon) = %i[code].each { |n| coupon.define_singleton_method(n) { 7 } }" }],
  ["def: a part", :same, { "a" => "def go(coupon) = coupon.define_singleton_method(\"co\" + \"de\") { 7 }" }],
  ["def: a part, interpolated", :same, { "a" => "def go(coupon) = %w[co].each { |n| coupon.define_singleton_method(\"\#{n}de\") { 7 } }" }],
  ["def: methods of a module", :same, { "a" => "module Src\n  def self.code = 7\nend\ndef go(coupon) = Src.singleton_methods.each { |n| coupon.define_singleton_method(n) { 7 } }" }],
  ["def: the methods of the object", :none, { "a" => "def go(coupon) = coupon.public_methods(false).each { |n| coupon.define_singleton_method(n) { 7 } }" }],
  ["def: the object's variables", :none, { "a" => "def go(coupon) = coupon.instance_variables.each { |n| #{V}(n, 7) }" }],
  ["def: a string that is run", :same, { "a" => "def go(coupon) = %w[code].each { |n| coupon.instance_eval(\"def \#{n} = 7\") }" }],
  ["def: a module made with a list", :same, { "a" => "def go(coupon)\n  odd = Module.new { %i[code].each { |n| define_method(n) { 7 } } }\n  coupon.extend(odd)\nend" }],
  ["def: a module made, name handed", :other, { "a" => "def go(coupon) = coupon.extend(Mold.of(:code))", "b" => "module Mold\n  def self.of(n) = Module.new { define_method(n) { 7 } }\nend" }],
  ["def: attr in a singleton class", :same, { "a" => "def go(coupon) = %i[code].each { |n| coupon.singleton_class.attr_reader(n) }" }],
  ["def: alias under a computed name", :same, { "a" => "def go(coupon) = %i[code].each { |n| coupon.singleton_class.alias_method(n, :object_id) }" }],
  ["def: undef under a computed name", :same, { "a" => "def go(coupon) = %i[code].each { |n| coupon.singleton_class.undef_method(n) }" }],

  ["send: a writer by a list", :same, { "a" => "def go(coupon) = %i[customer].each { |n| coupon.public_send(\"\#{n}=\", 7) }" }],
  ["send: a writer, parts added", :same, { "a" => "def go(coupon) = %w[customer].each { |n| coupon.public_send(n + \"=\", 7) }" }],
  ["send: extend by a list", :same, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = %i[extend].each { |n| coupon.public_send(n, Odd) }" }],
  ["send: extend in parts", :same, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = coupon.public_send(\"ext\" + \"end\", Odd)" }],
  ["send: extend, interpolated", :same, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = %w[end].each { |n| coupon.public_send(\"ext\#{n}\", Odd) }" }],
  ["send: a method object of the list", :same, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = [:extend].map { coupon.method(_1) }.each { _1.call(Odd) }" }],
  ["send: a method object, name handed", :other, { "a" => "module Odd\n  def code = 7\nend\ndef go(coupon) = Setter.set(coupon, :extend, Odd)", "b" => "module Setter\n  def self.set(coupon, k, v) = coupon.method(k).call(v)\nend" }]
].freeze

def taken(texts)
  Dir.mktmpdir do |root|
    paths = texts.to_h { |name, text| ["app/models/late_#{name}.rb", text] }
    paths.each do |path, text|
      FileUtils.mkdir_p(File.dirname(File.join(root, path)))
      File.write(File.join(root, path), text)
    end
    facts = Shop.facts
    facts = facts.with(inputs: facts.inputs.with(files: facts.inputs.files.merge(paths.transform_values { "" })))
    Sigfactory::Workspace.new(root, contracts: CONTRACTS).send(:written_variables, paths.keys, facts).keys
  end
end

def changes?(texts)
  code = "#{LIBRARY}\n#{texts.values.reverse.join("\n")}\ncoupon = Coupon.new\nbefore = coupon.code\ngo(coupon)\nafter = begin\n  coupon.code\nrescue NoMethodError\n  :gone\nend\nprint(before == after ? 'same' : 'changed')"
  out, = Open3.capture2e(RbConfig.ruby, "-e", code)
  out[/(same|changed)\z/] || "ERROR #{out[0, 160]}"
end

(FORMS + WHOLE).each do |name, shown, texts|
  keys = taken(texts)
  run = changes?(texts)
  verdict = if keys.any? then "taken" else run == "changed" ? "KEPT " : "kept " end
  puts format("%-6s %-6s %-38s %-8s %s", verdict, shown, name, run, keys.join(" "))
end
