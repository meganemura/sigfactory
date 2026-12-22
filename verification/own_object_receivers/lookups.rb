# frozen_string_literal: true

# Each check obtains an EXISTING module or class without writing its constant in
# the check's own block, and prints "label: ok" when the value is `equal?` to it.
# The expected value is the second argument, outside the block. An instance
# (Time.now) or a container that already holds the module may be in the block;
# then the surface.md row says so in its input column.
# Every module in the blocks other than Time and Comparable is a stand-in
# defined below for "a library's module".
#
# Run: GEM_PATH=<scratch gems>:<ruby's gems> ruby lookups.rb   (Ruby 3.4)
$VERBOSE = nil
$stdout.sync = true

gem "json", "2.9.1" # json 3.x drops create_additions and deep_const_get (rows 1.15, 5.07)
require "active_support/all"
require "active_support/testing/constant_lookup"
require "active_support/testing/constant_stubbing"
require "active_record"
require "active_job"
require "global_id"
require "zeitwerk"
require "json"
require "yaml"
require "yaml/store"
require "pstore"
require "tmpdir"
require "delegate"
require "digest"
require "forwardable"
require "optparse"
require "optparse/version"
require "erb"
require "uri"
require "objspace"
require "fiddle"

module Flat
  Alias = ::Time
end

module Lib
  Alias = ::Time
  TABLE = { time: ::Time }.freeze
  @held = ::Time
  @@held = ::Time
  class Error < StandardError; end
  class Base; end
  class Child < Base; end
  module Mixin
    def mixed = 1
    def itself_of_mixin = Module.nesting.first
  end
  class Thing; include Mixin; end
  module Inner
    def self.fail_here = raise(Error)
    def self.hand_block(&b) = instance_eval(&b)
    def self.a_proc = proc { 1 }
    def self.a_binding = (local = 1; binding)
    def self.boom! = no_such_method
    def self.plain = 1
    def self.label = caller_locations(0, 1).first.label
  end
  module Frozen
    def self.touch = @x = 1
    freeze
  end
  class JsonThing
    def self.json_creatable? = true
    def self.json_create(_h) = self
  end
  class Loaded
    def self._load(_s) = self
    def _dump(_n) = ""
  end
  module Refined
    refine(::Time) { def refined_by_lib = self.class }
  end
  # What a library may hand its caller. The checks call these, so that no check
  # writes the constant of the module it is after.
  def self.a_method = Inner.method(:plain)
  def self.a_proc = Inner.a_proc
  def self.a_binding = Inner.a_binding
  def self.run_block(&) = Inner.hand_block(&)
  def self.call_missing_method = Inner.boom!
  def self.name_missing_constant = Inner::Missing
  def self.write_to_frozen = Frozen.touch
  def self.raise_own = Inner.fail_here
  def self.run_plain = Inner.plain
  def self.frame_label = Inner.label
  def self.inner_singleton = Inner.singleton_class
  def self.config = { mod: Inner }
  def self.reflection = Order.reflect_on_association(:buyer)
  class Record < ActiveRecord::Base
    self.abstract_class = true
  end
  class Order < Record
    belongs_to :buyer, class_name: "Lib::Buyer"
    delegated_type :entry, types: %w[Lib::Buyer]
  end
  class Buyer < Record; end
end
ActiveJob::Base.logger = ActiveRecord::Base.logger = Logger.new(nil)
INNER = Lib::Inner

RESULTS = []
def report(label, ok, note = nil)
  RESULTS << ok
  puts "#{label}: #{ok ? "ok" : "NOT OK"}#{" (#{note})" if note}"
end

def check(label, expected)
  got = yield
  report(label, expected.equal?(got), expected.equal?(got) ? nil : got.inspect[0, 100])
rescue Exception => e # rubocop:disable Lint/RescueException
  report(label, false, "#{e.class}: #{e.message[0, 140]}")
end

# For a hook: the block installs it, triggers it, and returns the module that
# the hook should have seen. The hook's own code appends what it saw to `got`.
def hook(label)
  got = []
  expected = yield(got)
  report(label, got.any? { |g| expected.equal?(g) })
rescue Exception => e # rubocop:disable Lint/RescueException
  report(label, false, "#{e.class}: #{e.message[0, 140]}")
end

# ---- 1. by name
check("1.01", Time) { Object.const_get(:Time) }
check("1.02", Time) { "Time".constantize }
check("1.03", Time) { "Time".safe_constantize }
check("1.04", Time) { eval("Ti" + "me") }
check("1.05", Time) { binding.eval("Ti" + "me") }
check("1.06", Time) { Object.new.instance_eval("Ti" + "me") }
check("1.07", Time) { Module.new.module_eval("Ti" + "me") }
check("1.08", Time) { RubyVM::InstructionSequence.compile("Ti" + "me").eval }
check("1.09", Time) { ERB.new("<% $erb = Ti" + "me %>").result; $erb }
check("1.10", Time) do
  Dir.mktmpdir { |d| File.write("#{d}/f.rb", "$loaded = Ti" + "me"); load("#{d}/f.rb") }
  $loaded
end
check("1.11", Lib::Base) { b = Lib.send(:remove_const, :Base); Lib.const_set(:Base, b); b }
check("1.12", Time) { Delegator.const_missing(:Time) }
check("1.13", Digest::SHA256) { Digest(:SHA256) }
check("1.14", URI::HTTP) { URI.scheme_list["HTTP"] }
check("1.15", Time) { JSON.send(:deep_const_get, "Time") }
check("1.16", Time) { OptionParser.each_const("\\Atime\\z").first }
check("1.17", Time) do
  got = nil
  OptionParser.search_const(Flat, /\AAlias\z/) { |_owner, _name, const| got = const }
  got
end
check("1.18", Time) do
  Class.new { extend Forwardable; def_delegator "Ti" + "me", :itself, :clock }.new.clock
end
check("1.19", Time) { Class.new { delegate :itself, to: "::Ti" + "me" }.new.itself }
check("1.20", Time) do
  Fiddle::Function.new(Fiddle.dlopen(nil)["rb_path2class"], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOIDP)
    .call("Time").to_value
end
check("1.21", ActiveSupport::Cache::MemoryStore) { ActiveSupport::Cache.send(:retrieve_store_class, :memory_store) }
check("1.22", Time) do
  Class.new { include ActiveSupport::Testing::ConstantLookup }
    .determine_constant_from_test_name("TimeTest") { true }
end
check("1.23", Time) do
  ActiveSupport::Deprecation::DeprecatedConstantProxy.new("Old", "Time", ActiveSupport::Deprecation.new).itself
end
check("1.24", Time) do
  Module.new do
    include ActiveSupport::Deprecation::DeprecatedConstantAccessor
    deprecate_constant "Old", "Time", deprecator: ActiveSupport::Deprecation.new.tap { |d| d.silenced = true }
  end::Old
end
check("1.25", Time) { ActiveRecord::Base.polymorphic_class_for("Time") }
check("1.26", Lib::Buyer) { Lib::Order.sti_class_for("Lib::Buyer") }
check("1.27", Lib::Buyer) { Lib::Order.send(:compute_type, "Buyer") }
check("1.28", Lib::Buyer) { Lib::Order.reflect_on_association(:buyer).klass }
check("1.29", Lib::Buyer) do
  o = Lib::Order.allocate
  o.define_singleton_method(:entry_type) { "Lib::Buyer" }
  o.entry_class
end
check("1.30", ActiveRecord::Migration::Compatibility::V7_0) { ActiveRecord::Migration[7.0] }
check("1.31", ActiveJob::QueueAdapters::AsyncAdapter) { ActiveJob::QueueAdapters.lookup(:async) }
check("1.32", Lib::Buyer) { GlobalID.parse("gid://app/Lib::Buyer/1").model_class }
check("1.33", Lib::Inner) do
  got = nil
  Dir.mktmpdir do |d|
    File.write("#{d}/zz_loaded.rb", "ZzLoaded = Lib::Inner")
    l = Zeitwerk::Loader.new
    l.push_dir(d)
    l.on_load { |_cpath, value, _path| got = value }
    l.setup
    l.eager_load
  end
  got
end
check("1.34", Lib::Inner) do
  Lib.call_missing_method rescue Object.const_get($!.message[/for module (\S+)/, 1])
end

# ---- 2. from an object to its class, or between related modules
check("2.01", Time) { Time.now.class }
check("2.02", NilClass) { nil.singleton_class }
check("2.03", Time) { Time.now.singleton_class.superclass }
check("2.04", Lib::Base) { Lib::Child.superclass }
check("2.05", Lib::Child) { Lib::Base.subclasses.first }
check("2.06", Lib::Child) { Lib::Base.descendants.first }
check("2.07", Time) { Time.now.singleton_class.ancestors[1] }
check("2.08", Lib::Mixin) { Lib::Thing.ancestors[1] }
check("2.09", Lib::Mixin) { Lib::Thing.included_modules.first }
check("2.10", Lib::Inner) { Lib.inner_singleton.attached_object }
check("2.11", Lib) { INNER.module_parent }
check("2.12", Lib) { INNER.module_parents.first }
check("2.13", Lib::Mixin) { Lib::Thing.new.itself_of_mixin }
check("2.14", Time) { Lib::Refined.refinements.first.target }
check("2.15", Time) { ObjectSpace.internal_class_of(Time.now) }
check("2.16", Time) { Lib::Alias }
check("2.17", Psych) { YAML }
check("2.18", Time) { Lib.instance_variable_get(:@held) }
check("2.19", Time) { Lib.class_variable_get(:@@held) }
check("2.20", Time) { Lib::TABLE[:time] }
check("2.21", Lib::Buyer) { Lib::Order.reflect_on_association(:buyer).klass.unscoped.klass }
ActiveSupport::XmlMini.name # loads the default backend's file
check("2.22", ActiveSupport::XmlMini_REXML) { ActiveSupport::XmlMini.backend }
check("2.23", Lib::Order) { Lib.reflection.active_record }
check("2.24", Time) { Time.now.public_send(:class) }
check("2.25", Time) { [Time.now].map(&:class).first }
check("2.26", Time) { [Time.now].group_by(&:class).keys.first }
check("2.27", Time) { Time.now.method(:class).call }
check("2.28", Time) { Kernel.instance_method(:class).bind_call(Time.now) }
check("2.29", Time) { Struct.new(:t) { delegate :class, to: :t, prefix: true }.new(Time.now).t_class }
check("2.30", Time) { t = Time.now; t.singleton_class.alias_method(:kind, :class); t.kind }
check("2.31", Time) { Time.now.instance_eval("self.cl" + "ass") }

# ---- 3. from a Method, UnboundMethod, Proc, Binding, TracePoint, exception
check("3.01", Lib::Inner) { Lib.a_method.receiver }
check("3.02", Time) { Time.now.method(:year).owner }
check("3.03", Comparable) { 5.method(:clamp).unbind.owner }
check("3.04", Lib::Inner) { Lib.a_proc.binding.receiver }
check("3.05", Lib::Inner) { Lib.a_binding.receiver }
check("3.06", Lib::Inner) { Lib.a_binding.eval("self") }
check("3.07", Lib::Inner) { Lib.a_method.to_proc.binding.receiver }
check("3.08", Time) { b = Lib::TABLE.each_value.map { |held| binding }.first; b.local_variable_get(:held) }
check("3.09", Lib::Inner) { Lib.call_missing_method rescue $!.receiver }
check("3.10", Lib::Inner) { begin; Lib.name_missing_constant; rescue NameError => e; e.receiver; end }
check("3.11", Lib::Frozen) { Lib.write_to_frozen rescue $!.receiver }
check("3.12", Lib::Error) { Lib.raise_own rescue $!.class }
check("3.13", Lib::Inner) do
  h = Lib.config
  begin; h => { missing: }; rescue NoMatchingPatternKeyError => e; e.matchee[:mod]; end
end
check("3.14", Time) { begin; throw Lib::TABLE[:time]; rescue UncaughtThrowError => e; e.tag; end }
def trace(*events, pick, &work)
  got = []
  TracePoint.new(*events) { |tp| got << pick.call(tp) }.enable(&work)
  got
end
check("3.15", Lib::Inner) { trace(:call, :self.to_proc) { Lib.run_plain }.reverse.find { |x| x.is_a?(Module) } }
check("3.16", Lib::Mixin) { trace(:call, :defined_class.to_proc) { Lib::Thing.new.mixed }.find { |x| x.is_a?(Module) && x != Object && !x.singleton_class? } }
check("3.17", Lib::Inner) { trace(:call, ->(tp) { tp.binding.receiver }) { Lib.run_plain }.reverse.find { |x| x.is_a?(Module) } }
check("3.18", Time) { trace(:c_return, ->(tp) { tp.return_value }) { Lib::TABLE.fetch(:time) }.find { |x| x.is_a?(Module) } }
check("3.19", Lib::Mixin) do
  got = []
  set_trace_func(proc { |ev, _f, _l, _id, _b, klass| got << klass if ev == "call" })
  Lib::Thing.new.mixed
  set_trace_func(nil)
  got.find { |x| x.is_a?(Module) && !x.singleton_class? && x != Object }
end
check("3.20", Lib::Inner) do
  Object.const_get(Lib.frame_label[/\A[\w:]+/])
end

# ---- 4. by enumeration
check("4.01", Time) { ObjectSpace.each_object(Class).find { |c| c.name == "Time" } }
check("4.02", Time) { ObjectSpace.reachable_objects_from(Time.now).find { |c| c.is_a?(Class) } }
check("4.03", Time) { Object.constants.grep(/\ATime\z/).map { |n| Object.const_get(n) }.first }
check("4.04", Lib::Refined) { eval("using Lib::Refined; Module.used_modules", TOPLEVEL_BINDING.dup).first }
check("4.05", Time) { eval("using Lib::Refined; Module.used_refinements", TOPLEVEL_BINDING.dup).first.target }
check("4.06", Time) { Object.subclasses.find { |c| c.name == "Time" } }
check("4.07", Lib::Child) { ActiveSupport::DescendantsTracker.subclasses(Lib::Base).first }
check("4.08", Time) { Lib.instance_variables.map { |n| Lib.instance_variable_get(n) }.first }

# ---- 5. by deserialization
check("5.01", Time) { Marshal.load("\x04\bc\tTime".b) }
check("5.02", Comparable) { Marshal.load("\x04\bm\x0FComparable".b) }
check("5.03", Time) { YAML.unsafe_load("--- !ruby/class Time") }
check("5.04", Comparable) { YAML.unsafe_load("--- !ruby/module Comparable") }
check("5.05", Time) { YAML.load("--- !ruby/class Time", permitted_classes: ["Time"]) }
check("5.06", Lib::JsonThing) { JSON.parse('{"json_class":"Lib::JsonThing"}', create_additions: true) }
check("5.07", Time) do
  ActiveJob::Arguments.deserialize([{ "_aj_serialized" => "ActiveJob::Serializers::ModuleSerializer", "value" => "Time" }]).first
end
check("5.08", Time) do
  Dir.mktmpdir do |d|
    File.binwrite("#{d}/s", "\x04\b{\x06:\x06kc\tTime".b)
    PStore.new("#{d}/s").transaction(true) { |s| s[:k] }
  end
end
check("5.09", Time) do
  v = ActiveSupport::MessageVerifier.new("s", serializer: Marshal)
  v.verify(v.generate(Lib::TABLE[:time]))
end
check("5.10", Time) do
  c = ActiveSupport::Cache::MemoryStore.new
  c.write("k", Lib::TABLE[:time])
  c.read("k")
end
check("5.11", Time) { ActiveRecord::Coders::YAMLColumn.new(:x, unsafe_load: true).load("--- !ruby/class Time") }

# ---- 6. self or an argument in a method the VM calls
hook("6.01") { |got| m = Module.new; m.define_singleton_method(:const_missing) { |_n| got << self }; m::Nope; m }
hook("6.02") { |got| m = Module.new; m.define_singleton_method(:const_added) { |_n| got << self }; m.const_set(:X, 1); m }
hook("6.03") { |got| m = Module.new; m.define_singleton_method(:method_added) { |_n| got << self }; m.module_eval { def x = 1 }; m }
hook("6.04") { |got| m = Module.new; m.define_singleton_method(:method_removed) { |_n| got << self }; m.module_eval { def x = 1; remove_method :x }; m }
hook("6.05") { |got| m = Module.new; m.define_singleton_method(:method_undefined) { |_n| got << self }; m.module_eval { def x = 1; undef_method :x }; m }
hook("6.06") { |got| m = Module.new; m.define_singleton_method(:singleton_method_added) { |_n| got << self }; m.instance_eval { def self.x = 1 }; m }
hook("6.07") { |got| m = Module.new; m.define_singleton_method(:singleton_method_removed) { |_n| got << self }; m.define_singleton_method(:x) {}; m.singleton_class.remove_method(:x); m }
hook("6.08") { |got| m = Module.new; m.define_singleton_method(:singleton_method_undefined) { |_n| got << self }; m.define_singleton_method(:x) {}; m.singleton_class.undef_method(:x); m }
hook("6.09") { |got| c = Class.new; c.define_singleton_method(:inherited) { |_k| got << self }; Class.new(c); c }
hook("6.10") { |got| c = Class.new; c.define_singleton_method(:inherited) { |k| got << k }; Class.new(c) }
{ "6.11" => %i[included include], "6.13" => %i[append_features include], "6.15" => %i[prepended prepend], "6.17" => %i[prepend_features prepend] }.each do |id, (name, verb)|
  hook(id) { |got| m = Module.new; b = Class.new; m.define_singleton_method(name) { |x| got << x }; b.public_send(verb, m); b }
  hook(id.next) { |got| m = Module.new; b = Class.new; m.define_singleton_method(name) { |_x| got << self }; b.public_send(verb, m); m }
end
{ "6.19" => :extended, "6.21" => :extend_object }.each do |id, name|
  hook(id) { |got| m = Module.new; b = Module.new; m.define_singleton_method(name) { |x| got << x }; b.extend(m); b }
  hook(id.next) { |got| m = Module.new; m.define_singleton_method(name) { |_x| got << self }; Object.new.extend(m); m }
end
hook("6.23") { |got| m = Module.new; m.define_singleton_method(:method_missing) { |*_a| got << self }; m.nope; m }
hook("6.24") { |got| m = Module.new; m.define_singleton_method(:respond_to_missing?) { |*_a| got << self; false }; m.respond_to?(:nope); m }
hook("6.25") { |got| m = Module.new; m.singleton_class.define_method(:initialize_copy) { |o| got << o }; m.clone; m }
hook("6.26") { |got| m = Module.new; m.define_singleton_method(:===) { |_o| got << self; true }; case 1 when m then 1 end; m }
hook("6.27") { |got| c = Class.new(StandardError); c.define_singleton_method(:===) { |_o| got << self; true }; begin; raise "x"; rescue c; end; c }
hook("6.28") { |got| c = Class.new(StandardError); c.define_singleton_method(:exception) { |*a| got << self; new(*a) }; begin; raise c; rescue StandardError; end; c }
hook("6.29") { |got| m = Module.new; m.define_singleton_method(:to_s) { got << self; "m" }; "#{m}"; m }
hook("6.30") { |got| m = Module.new; m.define_singleton_method(:hash) { got << self; 1 }; h = { m => 1 }; h.size; m }
hook("6.31") { |got| m = Module.new; k = Object.new; k.define_singleton_method(:hash) { 7 }; k.define_singleton_method(:eql?) { |o| got << o; false }; m.define_singleton_method(:hash) { 7 }; { m => 1 }[k]; m }
hook("6.32") { |got| m = Module.new; m.define_singleton_method(:to_proc) { got << self; proc {} }; [1].each(&m); m }
hook("6.33") { |got| got << Lib.run_block { self }; Lib::Inner }
hook("6.34") { |got| m = Module.new; m.module_eval { got << self }; m }
hook("6.35") { |got| ActiveSupport.on_load(:snippet_hook) { got << self }; ActiveSupport.run_load_hooks(:snippet_hook, Lib::Base); Lib::Base }
hook("6.36") { |got| c = Module.new { extend ActiveSupport::Concern; included { got << self } }; b = Class.new; b.include(c); b }
hook("6.37") do |got|
  v = Class.new(ActiveModel::Validator) { define_method(:initialize) { |o| got << o[:class]; super(o) }; def validate(*) = nil }
  Class.new { include ActiveModel::Validations; validates_with v }
end
hook("6.38") { |got| m = Module.new { extend self; define_method(:me) { got << self } }; m.me; m }
hook("6.39") { |got| c = Class.new; c.define_singleton_method(:_load) { |_s| got << self }; Lib.const_set(:Tmp1, c); Marshal.load("\x04\bu:\x0ELib::Tmp1\x00".b); c }
hook("6.40") { |got| k = Object.new; k.define_singleton_method(:==) { |o| got << o; true }; [k].include?(Lib::TABLE[:time]); Time }

puts "ruby #{RUBY_VERSION}, json #{JSON::VERSION}, psych #{Psych::VERSION}, activesupport #{ActiveSupport::VERSION::STRING}, activerecord #{ActiveRecord::VERSION::STRING}, activejob #{ActiveJob::VERSION::STRING}, zeitwerk #{Zeitwerk::VERSION}, globalid #{Gem.loaded_specs["globalid"].version}"
puts "#{RESULTS.count(true)} ok, #{RESULTS.count(false)} not ok"
