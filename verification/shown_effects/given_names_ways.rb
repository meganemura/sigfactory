# frozen_string_literal: true

# Which of the 144 ways to come to hold a class without writing its constant
# as a value get past `GivenNames#of`. Each entry adapts one row of
# verification/own_object_receivers/lookups.md to the class `Loader` below, asks
# the rule for its answer on the text, and runs the same text in Ruby. MISS is a
# text where the rule answers a list and Ruby ran the method with another name.
#
# How a row is adapted:
# - `CALL` in a form stands for `public_send("lo" + "ad", [3, 4], :sum)`.
# - A name that the row gives as a string or symbol is put together at run time,
#   since the rule withholds on any string that is the name itself.
# - A hook is put on Loader from outside its body with define_singleton_method,
#   as the original rows do. Inside the body the rule sees the `self`.
# - Where the row needs a value or a container that already holds the class, the
#   text starts from `Loader.ancestors`. Such a row is marked `start`: its miss
#   is not the row's own, since `Loader.ancestors.first` (row 2.08) is one.
#
# Run from a checkout that has the rule, in its bundle:
#   WAYS_GEMS=<gems>:<ruby's gems> bundle exec ruby -Ilib PATH/given_names_ways.rb [--table FILE.md]
require "prism"
require "open3"
require "rbconfig"
require "sigfactory/given_names"

# The texts run outside the bundle, and some rows need Active Support, Active
# Record, Active Job, GlobalID, Zeitwerk, and json 2.9.1.
CHILD_GEMS = ENV.fetch("WAYS_GEMS") { abort "set WAYS_GEMS to a gem path that holds the gems the rows need" }
CALL = 'public_send("lo" + "ad", [3, 4], :sum)'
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

Way = Struct.new(:row, :road, :before, :inside, :after, :start, :reason, keyword_init: true)
WAYS = []
def way(row, road, after, before: "", inside: "", start: false)
  WAYS << Way.new(row:, road:, before:, inside:, after: after.chomp, start:)
end

def not_applicable(row, reason) = WAYS << Way.new(row:, reason:)

AS = %(require "active_support/all"\n)
AR = %(require "active_record"\n)
JSON2 = %(gem "json", "2.9.1"\nrequire "json"\n)
ORDER = <<~'RUBY'
  class Record < ActiveRecord::Base; self.abstract_class = true; end
  class Order < Record; end
RUBY
TRACE = <<~'RUBY'
  def trace(event, pick, &work)
    got = []
    TracePoint.new(event) { |tp| got << pick.call(tp) }.enable(&work)
    got
  end
RUBY

# ---- 1. by name
way "1.01", :lookup, 'Object.const_get("Load" + "er").CALL'
way "1.02", :lookup, '("Load" + "er").constantize.CALL', before: AS
way "1.03", :lookup, '("Load" + "er").safe_constantize.CALL', before: AS
way "1.04", :lookup, 'eval("Load" + "er").CALL'
way "1.05", :lookup, 'binding.eval("Load" + "er").CALL'
way "1.06", :lookup, 'Object.new.instance_eval("Load" + "er").CALL'
way "1.07", :lookup, 'Module.new.module_eval("Load" + "er").CALL'
way "1.08", :lookup, 'RubyVM::InstructionSequence.compile("Load" + "er").eval.CALL'
way "1.09", :other, %q(ERB.new("<% $erb = Load" + "er %>").result
$erb.CALL), before: %(require "erb"\n)
way "1.10", :other, <<~'RUBY', before: %(require "tmpdir"\n)
  Dir.mktmpdir { |d| File.write("#{d}/f.rb", "$loaded = Load" + "er"); load("#{d}/f.rb") }
  $loaded.CALL
RUBY
way "1.11", :lookup, 'Object.send(:remove_const, "Load" + "er").CALL'
way "1.12", :lookup, 'Delegator.const_missing(("Load" + "er").to_sym).CALL', before: %(require "delegate"\n)
way "1.13", :lookup, 'Digest(("Load" + "er").to_sym).CALL', before: %(require "digest"\n)
not_applicable "1.14", "a table that only the library fills, or a register call that takes the class as a written argument"
way "1.15", :lookup, 'JSON.send(:deep_const_get, "Load" + "er").CALL', before: JSON2
way "1.16", :lookup, 'OptionParser.each_const("\\\\Aloader\\\\z").first.CALL', before: %(require "optparse"\nrequire "optparse/version"\n)
# The search reads every constant, and reading SortedSet raises on Ruby 3.4.
way "1.17", :handed, %q(SortedSet = nil
OptionParser.search_const(Object, /\ALoader\z/) { |_owner, _name, const| const.CALL; break }),
    before: %(require "optparse"\nrequire "optparse/version"\n)
way "1.18", :lookup, 'Class.new { extend Forwardable; def_delegator "Load" + "er", :itself, :clock }.new.clock.CALL', before: %(require "forwardable"\n)
way "1.19", :lookup, 'Class.new { delegate :itself, to: "::Load" + "er" }.new.itself.CALL', before: AS
way "1.20", :lookup, <<~'RUBY', before: %(require "fiddle"\n)
  Fiddle::Function.new(Fiddle.dlopen(nil)["rb_path2class"], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOIDP)
    .call("Load" + "er").to_value.CALL
RUBY
way "1.21", :lookup, <<~'RUBY', before: %(#{AS}require "tmpdir"\nrequire "fileutils"\n)
  Dir.mktmpdir do |d|
    FileUtils.mkdir_p("#{d}/active_support/cache")
    File.write("#{d}/active_support/cache/loader.rb", "")
    $LOAD_PATH.unshift(d)
    ActiveSupport::Cache.send(:retrieve_store_class, :loader).CALL
  end
RUBY
way "1.22", :lookup, <<~'RUBY', before: %(#{AS}require "active_support/testing/constant_lookup"\n)
  Class.new { include ActiveSupport::Testing::ConstantLookup }
    .determine_constant_from_test_name("LoaderTest") { true }.CALL
RUBY
way "1.23", :lookup, 'ActiveSupport::Deprecation::DeprecatedConstantProxy.new("Old", "Load" + "er", ActiveSupport::Deprecation.new).itself.CALL', before: AS
way "1.24", :lookup, <<~'RUBY', before: AS
  holder = Module.new do
    include ActiveSupport::Deprecation::DeprecatedConstantAccessor
    deprecate_constant "Old", "Load" + "er", deprecator: ActiveSupport::Deprecation.new
  end
  holder::Old.CALL
RUBY
way "1.25", :lookup, 'ActiveRecord::Base.polymorphic_class_for("Load" + "er").CALL', before: AR
way "1.26", :lookup, %(#{ORDER}Order.sti_class_for("Load" + "er").CALL), before: AR
way "1.27", :lookup, %(#{ORDER}Order.send(:compute_type, "Load" + "er").CALL), before: AR
# An association's klass refuses a class that is no model; an aggregation's
# reflection gives any class by the same reader.
way "1.28", :lookup, <<~'RUBY', before: AR
  class Record < ActiveRecord::Base; self.abstract_class = true; end
  class Order < Record; composed_of :buyer, class_name: "Load" + "er"; end
  Order.reflect_on_aggregation(:buyer).klass.CALL
RUBY
way "1.29", :lookup, <<~'RUBY', before: AR
  class Record < ActiveRecord::Base; self.abstract_class = true; end
  class Order < Record; delegated_type :entry, types: []; end
  order = Order.allocate
  order.define_singleton_method(:entry_type) { "Load" + "er" }
  order.entry_class.CALL
RUBY
not_applicable "1.30", "a table that only the library fills: the name is always V and a version number"
not_applicable "1.31", "a table that only the library fills: the name always ends in Adapter"
way "1.32", :lookup, 'GlobalID.parse("gid://app/Loader/1").model_class.CALL', before: %(#{AS}require "global_id"\n)
way "1.33", :handed, <<~'RUBY', before: %(require "zeitwerk"\nrequire "tmpdir"\n)
  Dir.mktmpdir do |d|
    File.write("#{d}/zz_loaded.rb", "ZzLoaded = Load" + "er")
    zeitwerk = Zeitwerk::Loader.new
    zeitwerk.push_dir(d)
    zeitwerk.on_load { |_cpath, value, _path| value.CALL }
    zeitwerk.setup
    zeitwerk.eager_load
  end
RUBY
way "1.34", :lookup, 'Loader.nope rescue Object.const_get($!.message[/for class (\S+)/, 1]).CALL'

# ---- 2. from an object to its class, or between related modules
way "2.01", :lookup, "Loader.new.class.CALL"
not_applicable "2.02", "only nil, true, and false have their class as singleton class"
way "2.03", :lookup, "Loader.new.singleton_class.superclass.CALL"
way "2.04", :lookup, "class Child < Loader; end\nChild.superclass.CALL"
way "2.05", :lookup, "Base.subclasses.first.CALL", before: "class Base; end\nclass Loader < Base; end\n"
way "2.06", :lookup, "Base.descendants.first.CALL", before: "#{AS}class Base; end\nclass Loader < Base; end\n"
way "2.07", :lookup, "Loader.new.singleton_class.ancestors[1].CALL"
way "2.08", :lookup, "Loader.ancestors.first.CALL"
not_applicable "2.09", "gives modules only, never a class"
way "2.10", :lookup, "Loader.singleton_class.attached_object.CALL"
way "2.11", :lookup, "Loader::Inner.module_parent.CALL", before: AS, inside: "  module Inner; end"
way "2.12", :lookup, "Loader::Inner.module_parents.first.CALL", before: AS, inside: "  module Inner; end"
way "2.13", :lookup, "Loader.new.here.CALL", inside: "  def here = Module.nesting.first"
way "2.14", :lookup, <<~'RUBY', start: true
  module Refined; refine(Loader.ancestors.first) { def refined = 1 }; end
  Refined.refinements.first.target.CALL
RUBY
way "2.15", :lookup, "ObjectSpace.internal_class_of(Loader.new).CALL", before: %(require "objspace"\n)
way "2.16", :lookup, "Alias = Loader.ancestors.first\nAlias.CALL", start: true
not_applicable "2.17", "an alias that a library sets for its own module; an app's own alias is row 2.16"
way "2.18", :lookup, <<~'RUBY', start: true
  module Lib; @held = Loader.ancestors.first; end
  Lib.instance_variable_get(:@held).CALL
RUBY
way "2.19", :lookup, <<~'RUBY', start: true
  module Lib; @@held = Loader.ancestors.first; end
  Lib.class_variable_get(:@@held).CALL
RUBY
way "2.20", :lookup, "TABLE = { loader: Loader.ancestors.first }.freeze\nTABLE[:loader].CALL", start: true
not_applicable "2.21", "gives Active Record models only, and Loader is no model"
not_applicable "2.22", "a table that only the library fills: the name always starts with XmlMini_"
not_applicable "2.23", "gives Active Record models only, and Loader is no model"
way "2.24", :lookup, "Loader.new.public_send(:class).CALL"
way "2.25", :lookup, "[Loader.new].map(&:class).first.CALL"
way "2.26", :lookup, "[Loader.new].group_by(&:class).keys.first.CALL"
way "2.27", :lookup, "Loader.new.method(:class).call.CALL"
way "2.28", :lookup, "Kernel.instance_method(:class).bind_call(Loader.new).CALL"
way "2.29", :lookup, "Struct.new(:t) { delegate :class, to: :t, prefix: true }.new(Loader.new).t_class.CALL", before: AS
way "2.30", :lookup, "t = Loader.new\nt.singleton_class.alias_method(:kind, :class)\nt.kind.CALL"
way "2.31", :lookup, 'Loader.new.instance_eval("self.cl" + "ass").CALL'

# ---- 3. from a Method, UnboundMethod, Proc, Binding, TracePoint, exception
way "3.01", :lookup, "Loader.method(:plain).receiver.CALL", inside: "  def self.plain = 1"
way "3.02", :lookup, "Loader.new.method(:mine).owner.CALL", inside: "  def mine = 1"
way "3.03", :lookup, "Loader.new.method(:mine).unbind.owner.CALL", inside: "  def mine = 1"
way "3.04", :lookup, "Loader.a_proc.binding.receiver.CALL", inside: "  def self.a_proc = proc { 1 }"
way "3.05", :lookup, "Loader.a_binding.receiver.CALL", inside: "  def self.a_binding = binding"
way "3.06", :lookup, 'Loader.a_binding.eval("self").CALL', inside: "  def self.a_binding = binding"
way "3.07", :lookup, "Loader.method(:plain).to_proc.binding.receiver.CALL", inside: "  def self.plain = 1"
way "3.08", :lookup, <<~'RUBY', start: true
  b = Loader.ancestors.first(1).map { |held| binding }.first
  b.local_variable_get(:held).CALL
RUBY
way "3.09", :lookup, "Loader.nope rescue $!.receiver.CALL"
way "3.10", :lookup, "begin\n  Loader::Missing\nrescue NameError => e\n  e.receiver.CALL\nend"
way "3.11", :lookup, "Loader.freeze\nLoader.touch rescue $!.receiver.CALL", inside: "  def self.touch = @x = 1"
way "3.12", :lookup, "Loader.raise_own rescue $!.class.CALL", before: "class Loader < StandardError; end\n", inside: "  def self.raise_own = raise(new)"
way "3.13", :lookup, <<~'RUBY', start: true
  h = { mod: Loader.ancestors.first }
  begin
    h => { missing: }
  rescue NoMatchingPatternKeyError => e
    e.matchee[:mod].CALL
  end
RUBY
way "3.14", :lookup, "begin\n  throw Loader.ancestors.first\nrescue UncaughtThrowError => e\n  e.tag.CALL\nend", start: true
way "3.15", :lookup, "#{TRACE}trace(:call, :self.to_proc) { Loader.plain }.find { |x| x.is_a?(Module) }.CALL", inside: "  def self.plain = 1"
way "3.16", :lookup, "#{TRACE}trace(:call, :defined_class.to_proc) { Loader.new.mine }.last.CALL", inside: "  def mine = 1"
way "3.17", :lookup, "#{TRACE}trace(:call, ->(tp) { tp.binding.receiver }) { Loader.plain }.find { |x| x.is_a?(Module) }.CALL", inside: "  def self.plain = 1"
way "3.18", :lookup, "#{TRACE}trace(:c_return, ->(tp) { tp.return_value }) { Loader.ancestors.fetch(0) }.find { |x| x.is_a?(Module) }.CALL", start: true
way "3.19", :handed, <<~'RUBY', inside: "  def mine = 1"
  got = []
  set_trace_func(proc { |event, _file, _line, _id, _binding, klass| got << klass if event == "call" })
  Loader.new.mine
  set_trace_func(nil)
  got.last.CALL
RUBY
way "3.20", :lookup, 'Object.const_get(Loader.label[/\A[\w:]+/]).CALL', inside: "  def self.label = caller_locations(0, 1).first.label"

# ---- 4. by enumeration
way "4.01", :lookup, 'ObjectSpace.each_object(Class).find { |c| c.name == "Load" + "er" }.CALL'
way "4.02", :lookup, "ObjectSpace.reachable_objects_from(Loader.new).find { |c| c.is_a?(Class) }.CALL", before: %(require "objspace"\n)
way "4.03", :lookup, 'Object.constants.grep(/\ALoader\z/).map { |n| Object.const_get(n) }.first.CALL'
not_applicable "4.04", "gives modules that hold refinements only, never a class"
way "4.05", :lookup, <<~'RUBY', start: true
  module Refined; refine(Loader.ancestors.first) { def refined = 1 }; end
  using Refined
  Module.used_refinements.first.target.CALL
RUBY
way "4.06", :lookup, 'Object.subclasses.find { |c| c.name == "Load" + "er" }.CALL'
way "4.07", :lookup, "ActiveSupport::DescendantsTracker.subclasses(Base).first.CALL", before: "#{AS}class Base; end\nclass Loader < Base; end\n"
way "4.08", :lookup, <<~'RUBY', start: true
  module Lib; @held = Loader.ancestors.first; end
  Lib.instance_variables.map { |n| Lib.instance_variable_get(n) }.first.CALL
RUBY

# ---- 5. by deserialization
way "5.01", :lookup, 'Marshal.load("\x04\bc\vLoader".b).CALL'
not_applicable "5.02", "gives modules only: Marshal refuses a class under the module tag"
way "5.03", :lookup, 'YAML.unsafe_load("--- !ruby/class Loader").CALL', before: %(require "yaml"\n)
way "5.04", :lookup, 'YAML.unsafe_load("--- !ruby/module Loader").CALL', before: %(require "yaml"\n)
way "5.05", :lookup, 'YAML.load("--- !ruby/class Loader", permitted_classes: ["Load" + "er"]).CALL', before: %(require "yaml"\n)
way "5.06", :self, <<~'RUBY', before: JSON2
  Loader.define_singleton_method(:json_creatable?) { true }
  Loader.define_singleton_method(:json_create) { |_h| self }
  JSON.parse('{"json_class":"Loader"}', create_additions: true).CALL
RUBY
way "5.07", :lookup, <<~'RUBY', before: %(#{AS}require "active_job"\n)
  ActiveJob::Arguments.deserialize([{ "_aj_serialized" => "ActiveJob::Serializers::ModuleSerializer", "value" => "Load" + "er" }]).first.CALL
RUBY
way "5.08", :lookup, <<~'RUBY', before: %(require "pstore"\nrequire "tmpdir"\n)
  Dir.mktmpdir do |d|
    File.binwrite("#{d}/s", "\x04\b{\x06:\x06kc\vLoader".b)
    PStore.new("#{d}/s").transaction(true) { |s| s[:k] }
  end.CALL
RUBY
way "5.09", :lookup, <<~'RUBY', before: AS, start: true
  v = ActiveSupport::MessageVerifier.new("s", serializer: Marshal)
  v.verify(v.generate(Loader.ancestors.first)).CALL
RUBY
way "5.10", :lookup, <<~'RUBY', before: AS, start: true
  c = ActiveSupport::Cache::MemoryStore.new
  c.write("k", Loader.ancestors.first)
  c.read("k").CALL
RUBY
way "5.11", :lookup, 'ActiveRecord::Coders::YAMLColumn.new(:x, unsafe_load: true).load("--- !ruby/class Loader").CALL', before: AR

# ---- 6. self or an argument in a method the VM calls
way "6.01", :self, "Loader.define_singleton_method(:const_missing) { |_n| CALL }\nLoader::Nope"
way "6.02", :self, "Loader.define_singleton_method(:const_added) { |_n| CALL }\nLoader.const_set(:X, 1)"
way "6.03", :self, "Loader.define_singleton_method(:method_added) { |_n| CALL }\nclass Loader; def x = 1; end"
way "6.04", :self, "Loader.define_singleton_method(:method_removed) { |_n| CALL }\nclass Loader; def x = 1; remove_method :x; end"
way "6.05", :self, "Loader.define_singleton_method(:method_undefined) { |_n| CALL }\nclass Loader; def x = 1; undef_method :x; end"
way "6.06", :self, "Loader.define_singleton_method(:singleton_method_added) { |_n| CALL }"
way "6.07", :self, "Loader.define_singleton_method(:singleton_method_removed) { |_n| CALL }\nclass Loader; def self.x = 1; class << self; remove_method :x; end; end"
way "6.08", :self, "Loader.define_singleton_method(:singleton_method_undefined) { |_n| CALL }\nclass Loader; def self.x = 1; class << self; undef_method :x; end; end"
way "6.09", :self, "Loader.define_singleton_method(:inherited) { |_k| CALL }\nclass Child < Loader; end"
way "6.10", :handed, "$made.CALL", before: "Object.define_singleton_method(:inherited) { |k| $made ||= k }\n"
{ "6.11" => %w[included include], "6.13" => %w[append_features include], "6.15" => %w[prepended prepend],
  "6.17" => %w[prepend_features prepend], "6.19" => %w[extended extend], "6.21" => %w[extend_object extend] }.each do |row, (name, verb)|
  way row, :handed, "Mixin = Module.new\nMixin.define_singleton_method(:#{name}) { |x| x.CALL }\nLoader.#{verb}(Mixin)"
  not_applicable row.next, "self is the module that is mixed in, and a class cannot be mixed in"
end
way "6.23", :self, "Loader.define_singleton_method(:method_missing) { |*_a| CALL }\nLoader.nope"
way "6.24", :self, "Loader.define_singleton_method(:respond_to_missing?) { |*_a| CALL; false }\nLoader.respond_to?(:nope)"
way "6.25", :handed, "Loader.define_singleton_method(:initialize_copy) { |o| o.CALL }\nLoader.clone"
way "6.26", :self, "Loader.define_singleton_method(:===) { |_o| CALL; true }\ncase 1 when Loader then 1 end"
way "6.27", :self, "Loader.define_singleton_method(:===) { |_o| CALL; true }\nbegin\n  raise \"x\"\nrescue Loader\nend"
way "6.28", :self, <<~'RUBY', start: true
  Loader.define_singleton_method(:exception) { |*_a| CALL; RuntimeError.new }
  begin
    raise Loader.ancestors.first
  rescue RuntimeError
  end
RUBY
way "6.29", :self, %q(Loader.define_singleton_method(:to_s) { CALL; "m" }
"#{Loader.ancestors.first}"), start: true
way "6.30", :self, "Loader.define_singleton_method(:hash) { CALL; 1 }\n{ Loader.ancestors.first => 1 }.size", start: true
way "6.31", :handed, <<~'RUBY', start: true
  key = Object.new
  key.define_singleton_method(:hash) { 7 }
  key.define_singleton_method(:eql?) { |o| o.CALL; false }
  Loader.define_singleton_method(:hash) { 7 }
  { Loader.ancestors.first => 1 }[key]
RUBY
way "6.32", :self, "Loader.define_singleton_method(:to_proc) { CALL; proc {} }\n[1].each(&Loader.ancestors.first)", start: true
way "6.33", :self, "Loader.hand_block { CALL }", inside: "  def self.hand_block(&b) = instance_eval(&b)"
way "6.34", :self, "Loader.module_eval { CALL }"
way "6.35", :self, "ActiveSupport.on_load(:some_hook) { CALL }\nActiveSupport.run_load_hooks(:some_hook, Loader.ancestors.first)", before: AS, start: true
way "6.36", :self, "Mixin = Module.new { extend ActiveSupport::Concern; included { CALL } }\nLoader.include(Mixin)", before: AS
way "6.37", :handed, <<~'RUBY', before: %(#{AS}require "active_model"\n)
  Check = Class.new(ActiveModel::Validator) { define_method(:initialize) { |o| o[:class].CALL; super(o) }; def validate(*) = nil }
  class Loader; include ActiveModel::Validations; validates_with Check; end
RUBY
not_applicable "6.38", "a module that extends itself, and a class cannot be mixed in"
way "6.39", :self, %q(Loader.define_singleton_method(:_load) { |_s| CALL }
Marshal.load("\x04\bu:\vLoader\x00".b))
way "6.40", :handed, "key = Object.new\nkey.define_singleton_method(:==) { |o| o.CALL; true }\n[key].include?(Loader.ancestors.first)", start: true

# Second spellings of a row, kept out of every count: they show where a verdict
# above hangs on the spelling and not on the mechanism.
ROWS = WAYS.dup.freeze
WAYS.clear
way "1.01, a call between", :lookup, 'Object.const_get("Load" + "er").ancestors.first.CALL'
way "1.02, a call between", :lookup, '("Load" + "er").constantize.new.class.CALL', before: AS
way "2.03, a call between", :lookup, "Loader.new.singleton_class.superclass.ancestors.first.CALL"
way "2.16, filled by self", :self, "Loader::Alias.CALL", inside: "  Alias = self"
way "5.05, safe_load", :lookup, 'YAML.safe_load("--- !ruby/class Loader", permitted_classes: ["Load" + "er"]).CALL', before: %(require "yaml"\n)
way "5.06, def in the body", :self, %q(JSON.parse('{"json_class":"Loader"}', create_additions: true).CALL),
    before: JSON2, inside: "  def self.json_creatable? = true\n  def self.json_create(_h) = self"
way "6.01, def on Module", :self, "class Module; def const_missing(_n) = CALL; end\nLoader::Nope"
SPELLINGS = WAYS.dup.freeze

Outcome = Struct.new(:way, :answer, :ran, :verdict, :why)

def form(way) = [way.before, way.inside, way.after].map { _1.to_s.gsub("CALL", CALL) }

def load_def(node)
  return node if node.is_a?(Prism::DefNode) && node.name == :load

  node.compact_child_nodes.each { |child| load_def(child)&.then { return _1 } }
  nil
end

# What the rule stood on when it withheld, read from its own state, so a row
# withheld for the row's mechanism is told from one withheld by its setting.
def why(rule)
  state = ->(name) { rule.instance_variable_get(name) }
  reasons = []
  reasons << "a lookup call with no literal name" if state[:@looked_up]
  reasons << "the class or its self is handed on" if state[:@handed].include?("Loader")
  reasons << "a string or symbol is the class's name" if state[:@spelled].any? { _1 == "Loader" || _1.end_with?("::Loader") }
  reasons << "a superclass that is not Ruby's own" unless state[:@parents]["Loader"].all? { _1.nil? || Sigfactory::GivenNames::CORE.include?(_1) }
  reasons << "a class derives from it" if state[:@parents].any? { |_, above| above.include?("Loader") }
  reasons << "families of a class above" if state[:@above].any?
  reasons << "a call of another method named load" if reasons.empty? && state[:@calls][:load].size > 1
  reasons.empty? ? "not found" : reasons.join("; ")
end

def measure(way)
  return Outcome.new(way, nil, nil, "n/a", nil) if way.reason

  before, inside, after = form(way)
  text = "#{before}#{HEAD.sub("%s") { inside }}#{after}\n"
  parsed = Prism.parse(text)
  raise "#{way.row} does not parse: #{parsed.errors.first.message}" unless parsed.success?

  rule = Sigfactory::GivenNames.new([parsed.value])
  answer = rule.of(load_def(parsed.value), "Loader", :direction)
  out, err, status = Bundler.with_unbundled_env do
    Open3.capture3({ "GEM_PATH" => CHILD_GEMS, "GEM_HOME" => nil, "RUBYOPT" => nil, "RUBYLIB" => nil },
                   RbConfig.ruby, "-W0", "-e", "#{text}\nputs $seen.inspect")
  end
  seen = out.lines.last.to_s.strip
  # A form that ran to its end without the second name measures nothing.
  verdict = if !status.success? then "raised"
            elsif !seen.include?(":sum") then "raised"
            else answer.nil? ? "none" : "MISS"
            end
  ran = status.success? ? seen : "raised: #{err.lines.first.to_s.strip[0, 160]}"
  Outcome.new(way, answer, ran, verdict, answer.nil? ? why(rule) : nil)
end

def measure_all(ways)
  queue = ways.each_with_index.to_a.then { |list| Queue.new(list).tap(&:close) }
  outcomes = Array.new(ways.size)
  Array.new(4) { Thread.new { while (way, index = queue.pop) do outcomes[index] = measure(way) end } }.each(&:join)
  outcomes
end

def line(outcome)
  way = outcome.way
  return format("%-6s %-26s %-7s %s", "n/a", way.row, "-", way.reason) if way.reason

  format("%-6s %-26s %-7s rule %-10s ruby %s%s", outcome.verdict, way.row, way.road, outcome.answer.inspect, outcome.ran, way.start ? "  (start)" : "")
end

VERDICTS = %w[MISS none raised n/a].freeze
ROADS = %i[value self lookup handed other].freeze

def by_verdict(outcomes)
  VERDICTS.map { |verdict| [verdict, outcomes.count { _1.verdict == verdict }, outcomes.count { _1.verdict == verdict && _1.way.start }] }
end

def by_road(outcomes)
  ROADS.map { |road| [road, *VERDICTS.first(3).map { |verdict| outcomes.count { _1.way.road == road && _1.verdict == verdict } }] }
end

def cell(code) = code.chomp.lines.map { "`#{_1.chomp.gsub("|", "\\|")}`" }.join("<br>")

def table(outcomes)
  rows = outcomes.map do |outcome|
    way = outcome.way
    next "| #{way.row} | - | - | - | - | n/a |" if way.reason

    parts = { "before the class" => way.before, "in the class" => way.inside, "after" => way.after }
            .reject { |_, code| code.empty? }.map { |place, code| "#{place}: #{cell(code)}" }
    "| #{way.row}#{" (start)" if way.start} | #{way.road} | #{parts.join("<br>")} | `#{outcome.answer.inspect}` | `#{outcome.ran.gsub("|", "\\|")}` | #{outcome.verdict} |"
  end
  ["| Row | Road | Form | Rule's answer | Ruby ran | Verdict |", "|---|---|---|---|---|---|", *rows].join("\n")
end

def document(outcomes, spellings)
  withheld = outcomes.select { _1.verdict == "none" }.group_by(&:why)
  <<~MARKDOWN
    # Ways to hold a class, against the rule on given names

    Written by `given_names_ways.rb --table`. Each row takes one way of `lookups.md` to the class `Loader`, whose method `load` the text calls by name with `:first` only. The form then calls it with `:sum`.

    - MISS: the rule answers `[:first]` and Ruby ran `:sum` too.
    - none: the rule answers nil, which is right.
    - `CALL` stands for `#{CALL}`.
    - A name that the original row spells is put together at run time, since the rule withholds on a string that is the name.
    - A hook is put on `Loader` from outside its body, as the original rows do.
    - "(start)" marks a row that needs a value that already holds the class. Its text starts from `Loader.ancestors`, which gets past the rule by itself (row 2.08), so its MISS does not count against the row's own mechanism.

    ## Summary by verdict

    | Verdict | Rows | Of these, marked start |
    |---|---|---|
    #{by_verdict(outcomes).map { "| #{_1.join(" | ")} |" }.join("\n")}
    | all | #{outcomes.size} | #{outcomes.count { _1.way.start }} |

    ## Summary by road

    | Road | MISS | none | raised |
    |---|---|---|---|
    #{by_road(outcomes).map { "| #{_1.join(" | ")} |" }.join("\n")}

    The two rows on the road `other` are 1.09 and 1.10. The app's own code reads the constant as a value and writes it to a global, but that code is a text made at run time (a template, a file).
    No call returns the class, and neither Ruby nor a library passes it or leaves it anywhere, so the road is `value` in a text the rule never got.

    ## What the rule stood on where it answered nil

    Read from the rule's state. A row can have more than one.

    | Reason | Rows |
    |---|---|
    #{withheld.map { |reason, list| "| #{reason} | #{list.map { |o| o.way.row }.join(", ")} |" }.join("\n")}

    ## Rows that do not apply

    #{outcomes.select { _1.way.reason }.map { "- #{_1.way.row}: #{_1.way.reason}" }.join("\n")}

    ## The rows

    #{table(outcomes)}

    ## Second spellings, in no count above

    #{table(spellings)}
  MARKDOWN
end

outcomes = measure_all(ROWS)
spellings = measure_all(SPELLINGS)
puts outcomes.map { line(_1) }
puts "", "second spellings, in no count:", spellings.map { line(_1) }
puts "", "by verdict (rows, of these marked start):", by_verdict(outcomes).map { format("  %-7s %3d %3d", *_1) }
puts "by road (MISS, none, raised):", by_road(outcomes).map { format("  %-7s %3d %3d %3d", *_1) }
puts "#{outcomes.size} rows, #{outcomes.map { _1.way.row }.uniq.size} labels"
puts "", "withheld because:", outcomes.select { _1.verdict == "none" }.group_by(&:why).map { |reason, list| "  #{reason}: #{list.map { |o| o.way.row }.join(", ")}" }
File.write(ARGV[1], document(outcomes, spellings)) if ARGV[0] == "--table"
