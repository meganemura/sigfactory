# Ways to hold a class, against the rule on given names

Written by `given_names_ways.rb --table`. Each row takes one way of `lookups.md` to the class `Loader`, whose method `load` the text calls by name with `:first` only. The form then calls it with `:sum`.

- MISS: the rule answers `[:first]` and Ruby ran `:sum` too.
- none: the rule answers nil, which is right.
- `CALL` stands for `public_send("lo" + "ad", [3, 4], :sum)`.
- A name that the original row spells is put together at run time, since the rule withholds on a string that is the name.
- A hook is put on `Loader` from outside its body, as the original rows do.
- "(start)" marks a row that needs a value that already holds the class. Its text starts from `Loader.ancestors`, which gets past the rule by itself (row 2.08), so its MISS does not count against the row's own mechanism.

## Summary by verdict

| Verdict | Rows | Of these, marked start |
|---|---|---|
| MISS | 92 | 20 |
| none | 34 | 0 |
| raised | 0 | 0 |
| n/a | 18 | 0 |
| all | 144 | 20 |

## Summary by road

| Road | MISS | none | raised |
|---|---|---|---|
| value | 0 | 0 | 0 |
| self | 18 | 5 | 0 |
| lookup | 66 | 21 | 0 |
| handed | 6 | 8 | 0 |
| other | 2 | 0 | 0 |

The two rows on the road `other` are 1.09 and 1.10. The app's own code reads the constant as a value and writes it to a global, but that code is a text made at run time (a template, a file).
No call returns the class, and neither Ruby nor a library passes it or leaves it anywhere, so the road is `value` in a text the rule never got.

## What the rule stood on where it answered nil

Read from the rule's state. A row can have more than one.

| Reason | Rows |
|---|---|
| a lookup call with no literal name | 1.01, 1.02, 1.03, 1.12, 1.34, 2.03, 2.11, 3.20, 4.01, 4.03 |
| a lookup call with no literal name; a class derives from it | 2.04 |
| a superclass that is not Ruby's own; families of a class above | 2.05, 2.06, 4.07 |
| a lookup call with no literal name; the class or its self is handed on | 2.10 |
| the class or its self is handed on | 3.01, 3.07, 3.11, 6.11, 6.13, 6.15, 6.17, 6.19, 6.21, 6.25, 6.26, 6.33, 6.34, 6.36, 6.37 |
| a superclass that is not Ruby's own | 3.12 |
| families of a class above | 4.06 |
| a call of another method named load | 5.05 |
| a class derives from it | 6.09 |

## Rows that do not apply

- 1.14: a table that only the library fills, or a register call that takes the class as a written argument
- 1.30: a table that only the library fills: the name is always V and a version number
- 1.31: a table that only the library fills: the name always ends in Adapter
- 2.02: only nil, true, and false have their class as singleton class
- 2.09: gives modules only, never a class
- 2.17: an alias that a library sets for its own module; an app's own alias is row 2.16
- 2.21: gives Active Record models only, and Loader is no model
- 2.22: a table that only the library fills: the name always starts with XmlMini_
- 2.23: gives Active Record models only, and Loader is no model
- 4.04: gives modules that hold refinements only, never a class
- 5.02: gives modules only: Marshal refuses a class under the module tag
- 6.12: self is the module that is mixed in, and a class cannot be mixed in
- 6.14: self is the module that is mixed in, and a class cannot be mixed in
- 6.16: self is the module that is mixed in, and a class cannot be mixed in
- 6.18: self is the module that is mixed in, and a class cannot be mixed in
- 6.20: self is the module that is mixed in, and a class cannot be mixed in
- 6.22: self is the module that is mixed in, and a class cannot be mixed in
- 6.38: a module that extends itself, and a class cannot be mixed in

## The rows

| Row | Road | Form | Rule's answer | Ruby ran | Verdict |
|---|---|---|---|---|---|
| 1.01 | lookup | after: `Object.const_get("Load" + "er").CALL` | `nil` | `[:first, :sum]` | none |
| 1.02 | lookup | before the class: `require "active_support/all"`<br>after: `("Load" + "er").constantize.CALL` | `nil` | `[:first, :sum]` | none |
| 1.03 | lookup | before the class: `require "active_support/all"`<br>after: `("Load" + "er").safe_constantize.CALL` | `nil` | `[:first, :sum]` | none |
| 1.04 | lookup | after: `eval("Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.05 | lookup | after: `binding.eval("Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.06 | lookup | after: `Object.new.instance_eval("Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.07 | lookup | after: `Module.new.module_eval("Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.08 | lookup | after: `RubyVM::InstructionSequence.compile("Load" + "er").eval.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.09 | other | before the class: `require "erb"`<br>after: `ERB.new("<% $erb = Load" + "er %>").result`<br>`$erb.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.10 | other | before the class: `require "tmpdir"`<br>after: `Dir.mktmpdir { \|d\| File.write("#{d}/f.rb", "$loaded = Load" + "er"); load("#{d}/f.rb") }`<br>`$loaded.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.11 | lookup | after: `Object.send(:remove_const, "Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.12 | lookup | before the class: `require "delegate"`<br>after: `Delegator.const_missing(("Load" + "er").to_sym).CALL` | `nil` | `[:first, :sum]` | none |
| 1.13 | lookup | before the class: `require "digest"`<br>after: `Digest(("Load" + "er").to_sym).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.14 | - | - | - | - | n/a |
| 1.15 | lookup | before the class: `gem "json", "2.9.1"`<br>`require "json"`<br>after: `JSON.send(:deep_const_get, "Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.16 | lookup | before the class: `require "optparse"`<br>`require "optparse/version"`<br>after: `OptionParser.each_const("\\Aloader\\z").first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.17 | handed | before the class: `require "optparse"`<br>`require "optparse/version"`<br>after: `SortedSet = nil`<br>`OptionParser.search_const(Object, /\ALoader\z/) { \|_owner, _name, const\| const.CALL; break }` | `[:first]` | `[:first, :sum]` | MISS |
| 1.18 | lookup | before the class: `require "forwardable"`<br>after: `Class.new { extend Forwardable; def_delegator "Load" + "er", :itself, :clock }.new.clock.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.19 | lookup | before the class: `require "active_support/all"`<br>after: `Class.new { delegate :itself, to: "::Load" + "er" }.new.itself.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.20 | lookup | before the class: `require "fiddle"`<br>after: `Fiddle::Function.new(Fiddle.dlopen(nil)["rb_path2class"], [Fiddle::TYPE_VOIDP], Fiddle::TYPE_VOIDP)`<br>`  .call("Load" + "er").to_value.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.21 | lookup | before the class: `require "active_support/all"`<br>`require "tmpdir"`<br>`require "fileutils"`<br>after: `Dir.mktmpdir do \|d\|`<br>`  FileUtils.mkdir_p("#{d}/active_support/cache")`<br>`  File.write("#{d}/active_support/cache/loader.rb", "")`<br>`  $LOAD_PATH.unshift(d)`<br>`  ActiveSupport::Cache.send(:retrieve_store_class, :loader).CALL`<br>`end` | `[:first]` | `[:first, :sum]` | MISS |
| 1.22 | lookup | before the class: `require "active_support/all"`<br>`require "active_support/testing/constant_lookup"`<br>after: `Class.new { include ActiveSupport::Testing::ConstantLookup }`<br>`  .determine_constant_from_test_name("LoaderTest") { true }.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.23 | lookup | before the class: `require "active_support/all"`<br>after: `ActiveSupport::Deprecation::DeprecatedConstantProxy.new("Old", "Load" + "er", ActiveSupport::Deprecation.new).itself.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.24 | lookup | before the class: `require "active_support/all"`<br>after: `holder = Module.new do`<br>`  include ActiveSupport::Deprecation::DeprecatedConstantAccessor`<br>`  deprecate_constant "Old", "Load" + "er", deprecator: ActiveSupport::Deprecation.new`<br>`end`<br>`holder::Old.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.25 | lookup | before the class: `require "active_record"`<br>after: `ActiveRecord::Base.polymorphic_class_for("Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.26 | lookup | before the class: `require "active_record"`<br>after: `class Record < ActiveRecord::Base; self.abstract_class = true; end`<br>`class Order < Record; end`<br>`Order.sti_class_for("Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.27 | lookup | before the class: `require "active_record"`<br>after: `class Record < ActiveRecord::Base; self.abstract_class = true; end`<br>`class Order < Record; end`<br>`Order.send(:compute_type, "Load" + "er").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.28 | lookup | before the class: `require "active_record"`<br>after: `class Record < ActiveRecord::Base; self.abstract_class = true; end`<br>`class Order < Record; composed_of :buyer, class_name: "Load" + "er"; end`<br>`Order.reflect_on_aggregation(:buyer).klass.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.29 | lookup | before the class: `require "active_record"`<br>after: `class Record < ActiveRecord::Base; self.abstract_class = true; end`<br>`class Order < Record; delegated_type :entry, types: []; end`<br>`order = Order.allocate`<br>`order.define_singleton_method(:entry_type) { "Load" + "er" }`<br>`order.entry_class.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.30 | - | - | - | - | n/a |
| 1.31 | - | - | - | - | n/a |
| 1.32 | lookup | before the class: `require "active_support/all"`<br>`require "global_id"`<br>after: `GlobalID.parse("gid://app/Loader/1").model_class.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.33 | handed | before the class: `require "zeitwerk"`<br>`require "tmpdir"`<br>after: `Dir.mktmpdir do \|d\|`<br>`  File.write("#{d}/zz_loaded.rb", "ZzLoaded = Load" + "er")`<br>`  zeitwerk = Zeitwerk::Loader.new`<br>`  zeitwerk.push_dir(d)`<br>`  zeitwerk.on_load { \|_cpath, value, _path\| value.CALL }`<br>`  zeitwerk.setup`<br>`  zeitwerk.eager_load`<br>`end` | `[:first]` | `[:first, :sum]` | MISS |
| 1.34 | lookup | after: `Loader.nope rescue Object.const_get($!.message[/for class (\S+)/, 1]).CALL` | `nil` | `[:first, :sum]` | none |
| 2.01 | lookup | after: `Loader.new.class.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.02 | - | - | - | - | n/a |
| 2.03 | lookup | after: `Loader.new.singleton_class.superclass.CALL` | `nil` | `[:first, :sum]` | none |
| 2.04 | lookup | after: `class Child < Loader; end`<br>`Child.superclass.CALL` | `nil` | `[:first, :sum]` | none |
| 2.05 | lookup | before the class: `class Base; end`<br>`class Loader < Base; end`<br>after: `Base.subclasses.first.CALL` | `nil` | `[:first, :sum]` | none |
| 2.06 | lookup | before the class: `require "active_support/all"`<br>`class Base; end`<br>`class Loader < Base; end`<br>after: `Base.descendants.first.CALL` | `nil` | `[:first, :sum]` | none |
| 2.07 | lookup | after: `Loader.new.singleton_class.ancestors[1].CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.08 | lookup | after: `Loader.ancestors.first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.09 | - | - | - | - | n/a |
| 2.10 | lookup | after: `Loader.singleton_class.attached_object.CALL` | `nil` | `[:first, :sum]` | none |
| 2.11 | lookup | before the class: `require "active_support/all"`<br>in the class: `  module Inner; end`<br>after: `Loader::Inner.module_parent.CALL` | `nil` | `[:first, :sum]` | none |
| 2.12 | lookup | before the class: `require "active_support/all"`<br>in the class: `  module Inner; end`<br>after: `Loader::Inner.module_parents.first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.13 | lookup | in the class: `  def here = Module.nesting.first`<br>after: `Loader.new.here.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.14 (start) | lookup | after: `module Refined; refine(Loader.ancestors.first) { def refined = 1 }; end`<br>`Refined.refinements.first.target.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.15 | lookup | before the class: `require "objspace"`<br>after: `ObjectSpace.internal_class_of(Loader.new).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.16 (start) | lookup | after: `Alias = Loader.ancestors.first`<br>`Alias.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.17 | - | - | - | - | n/a |
| 2.18 (start) | lookup | after: `module Lib; @held = Loader.ancestors.first; end`<br>`Lib.instance_variable_get(:@held).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.19 (start) | lookup | after: `module Lib; @@held = Loader.ancestors.first; end`<br>`Lib.class_variable_get(:@@held).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.20 (start) | lookup | after: `TABLE = { loader: Loader.ancestors.first }.freeze`<br>`TABLE[:loader].CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.21 | - | - | - | - | n/a |
| 2.22 | - | - | - | - | n/a |
| 2.23 | - | - | - | - | n/a |
| 2.24 | lookup | after: `Loader.new.public_send(:class).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.25 | lookup | after: `[Loader.new].map(&:class).first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.26 | lookup | after: `[Loader.new].group_by(&:class).keys.first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.27 | lookup | after: `Loader.new.method(:class).call.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.28 | lookup | after: `Kernel.instance_method(:class).bind_call(Loader.new).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.29 | lookup | before the class: `require "active_support/all"`<br>after: `Struct.new(:t) { delegate :class, to: :t, prefix: true }.new(Loader.new).t_class.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.30 | lookup | after: `t = Loader.new`<br>`t.singleton_class.alias_method(:kind, :class)`<br>`t.kind.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.31 | lookup | after: `Loader.new.instance_eval("self.cl" + "ass").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.01 | lookup | in the class: `  def self.plain = 1`<br>after: `Loader.method(:plain).receiver.CALL` | `nil` | `[:first, :sum]` | none |
| 3.02 | lookup | in the class: `  def mine = 1`<br>after: `Loader.new.method(:mine).owner.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.03 | lookup | in the class: `  def mine = 1`<br>after: `Loader.new.method(:mine).unbind.owner.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.04 | lookup | in the class: `  def self.a_proc = proc { 1 }`<br>after: `Loader.a_proc.binding.receiver.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.05 | lookup | in the class: `  def self.a_binding = binding`<br>after: `Loader.a_binding.receiver.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.06 | lookup | in the class: `  def self.a_binding = binding`<br>after: `Loader.a_binding.eval("self").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.07 | lookup | in the class: `  def self.plain = 1`<br>after: `Loader.method(:plain).to_proc.binding.receiver.CALL` | `nil` | `[:first, :sum]` | none |
| 3.08 (start) | lookup | after: `b = Loader.ancestors.first(1).map { \|held\| binding }.first`<br>`b.local_variable_get(:held).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.09 | lookup | after: `Loader.nope rescue $!.receiver.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.10 | lookup | after: `begin`<br>`  Loader::Missing`<br>`rescue NameError => e`<br>`  e.receiver.CALL`<br>`end` | `[:first]` | `[:first, :sum]` | MISS |
| 3.11 | lookup | in the class: `  def self.touch = @x = 1`<br>after: `Loader.freeze`<br>`Loader.touch rescue $!.receiver.CALL` | `nil` | `[:first, :sum]` | none |
| 3.12 | lookup | before the class: `class Loader < StandardError; end`<br>in the class: `  def self.raise_own = raise(new)`<br>after: `Loader.raise_own rescue $!.class.CALL` | `nil` | `[:first, :sum]` | none |
| 3.13 (start) | lookup | after: `h = { mod: Loader.ancestors.first }`<br>`begin`<br>`  h => { missing: }`<br>`rescue NoMatchingPatternKeyError => e`<br>`  e.matchee[:mod].CALL`<br>`end` | `[:first]` | `[:first, :sum]` | MISS |
| 3.14 (start) | lookup | after: `begin`<br>`  throw Loader.ancestors.first`<br>`rescue UncaughtThrowError => e`<br>`  e.tag.CALL`<br>`end` | `[:first]` | `[:first, :sum]` | MISS |
| 3.15 | lookup | in the class: `  def self.plain = 1`<br>after: `def trace(event, pick, &work)`<br>`  got = []`<br>`  TracePoint.new(event) { \|tp\| got << pick.call(tp) }.enable(&work)`<br>`  got`<br>`end`<br>`trace(:call, :self.to_proc) { Loader.plain }.find { \|x\| x.is_a?(Module) }.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.16 | lookup | in the class: `  def mine = 1`<br>after: `def trace(event, pick, &work)`<br>`  got = []`<br>`  TracePoint.new(event) { \|tp\| got << pick.call(tp) }.enable(&work)`<br>`  got`<br>`end`<br>`trace(:call, :defined_class.to_proc) { Loader.new.mine }.last.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.17 | lookup | in the class: `  def self.plain = 1`<br>after: `def trace(event, pick, &work)`<br>`  got = []`<br>`  TracePoint.new(event) { \|tp\| got << pick.call(tp) }.enable(&work)`<br>`  got`<br>`end`<br>`trace(:call, ->(tp) { tp.binding.receiver }) { Loader.plain }.find { \|x\| x.is_a?(Module) }.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.18 (start) | lookup | after: `def trace(event, pick, &work)`<br>`  got = []`<br>`  TracePoint.new(event) { \|tp\| got << pick.call(tp) }.enable(&work)`<br>`  got`<br>`end`<br>`trace(:c_return, ->(tp) { tp.return_value }) { Loader.ancestors.fetch(0) }.find { \|x\| x.is_a?(Module) }.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.19 | handed | in the class: `  def mine = 1`<br>after: `got = []`<br>`set_trace_func(proc { \|event, _file, _line, _id, _binding, klass\| got << klass if event == "call" })`<br>`Loader.new.mine`<br>`set_trace_func(nil)`<br>`got.last.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 3.20 | lookup | in the class: `  def self.label = caller_locations(0, 1).first.label`<br>after: `Object.const_get(Loader.label[/\A[\w:]+/]).CALL` | `nil` | `[:first, :sum]` | none |
| 4.01 | lookup | after: `ObjectSpace.each_object(Class).find { \|c\| c.name == "Load" + "er" }.CALL` | `nil` | `[:first, :sum]` | none |
| 4.02 | lookup | before the class: `require "objspace"`<br>after: `ObjectSpace.reachable_objects_from(Loader.new).find { \|c\| c.is_a?(Class) }.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 4.03 | lookup | after: `Object.constants.grep(/\ALoader\z/).map { \|n\| Object.const_get(n) }.first.CALL` | `nil` | `[:first, :sum]` | none |
| 4.04 | - | - | - | - | n/a |
| 4.05 (start) | lookup | after: `module Refined; refine(Loader.ancestors.first) { def refined = 1 }; end`<br>`using Refined`<br>`Module.used_refinements.first.target.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 4.06 | lookup | after: `Object.subclasses.find { \|c\| c.name == "Load" + "er" }.CALL` | `nil` | `[:first, :sum]` | none |
| 4.07 | lookup | before the class: `require "active_support/all"`<br>`class Base; end`<br>`class Loader < Base; end`<br>after: `ActiveSupport::DescendantsTracker.subclasses(Base).first.CALL` | `nil` | `[:first, :sum]` | none |
| 4.08 (start) | lookup | after: `module Lib; @held = Loader.ancestors.first; end`<br>`Lib.instance_variables.map { \|n\| Lib.instance_variable_get(n) }.first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.01 | lookup | after: `Marshal.load("\x04\bc\vLoader".b).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.02 | - | - | - | - | n/a |
| 5.03 | lookup | before the class: `require "yaml"`<br>after: `YAML.unsafe_load("--- !ruby/class Loader").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.04 | lookup | before the class: `require "yaml"`<br>after: `YAML.unsafe_load("--- !ruby/module Loader").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.05 | lookup | before the class: `require "yaml"`<br>after: `YAML.load("--- !ruby/class Loader", permitted_classes: ["Load" + "er"]).CALL` | `nil` | `[:first, :sum]` | none |
| 5.06 | self | before the class: `gem "json", "2.9.1"`<br>`require "json"`<br>after: `Loader.define_singleton_method(:json_creatable?) { true }`<br>`Loader.define_singleton_method(:json_create) { \|_h\| self }`<br>`JSON.parse('{"json_class":"Loader"}', create_additions: true).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.07 | lookup | before the class: `require "active_support/all"`<br>`require "active_job"`<br>after: `ActiveJob::Arguments.deserialize([{ "_aj_serialized" => "ActiveJob::Serializers::ModuleSerializer", "value" => "Load" + "er" }]).first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.08 | lookup | before the class: `require "pstore"`<br>`require "tmpdir"`<br>after: `Dir.mktmpdir do \|d\|`<br>`  File.binwrite("#{d}/s", "\x04\b{\x06:\x06kc\vLoader".b)`<br>`  PStore.new("#{d}/s").transaction(true) { \|s\| s[:k] }`<br>`end.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.09 (start) | lookup | before the class: `require "active_support/all"`<br>after: `v = ActiveSupport::MessageVerifier.new("s", serializer: Marshal)`<br>`v.verify(v.generate(Loader.ancestors.first)).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.10 (start) | lookup | before the class: `require "active_support/all"`<br>after: `c = ActiveSupport::Cache::MemoryStore.new`<br>`c.write("k", Loader.ancestors.first)`<br>`c.read("k").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.11 | lookup | before the class: `require "active_record"`<br>after: `ActiveRecord::Coders::YAMLColumn.new(:x, unsafe_load: true).load("--- !ruby/class Loader").CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 6.01 | self | after: `Loader.define_singleton_method(:const_missing) { \|_n\| CALL }`<br>`Loader::Nope` | `[:first]` | `[:first, :sum]` | MISS |
| 6.02 | self | after: `Loader.define_singleton_method(:const_added) { \|_n\| CALL }`<br>`Loader.const_set(:X, 1)` | `[:first]` | `[:first, :sum]` | MISS |
| 6.03 | self | after: `Loader.define_singleton_method(:method_added) { \|_n\| CALL }`<br>`class Loader; def x = 1; end` | `[:first]` | `[:first, :sum]` | MISS |
| 6.04 | self | after: `Loader.define_singleton_method(:method_removed) { \|_n\| CALL }`<br>`class Loader; def x = 1; remove_method :x; end` | `[:first]` | `[:first, :sum]` | MISS |
| 6.05 | self | after: `Loader.define_singleton_method(:method_undefined) { \|_n\| CALL }`<br>`class Loader; def x = 1; undef_method :x; end` | `[:first]` | `[:first, :sum]` | MISS |
| 6.06 | self | after: `Loader.define_singleton_method(:singleton_method_added) { \|_n\| CALL }` | `[:first]` | `[:first, :sum]` | MISS |
| 6.07 | self | after: `Loader.define_singleton_method(:singleton_method_removed) { \|_n\| CALL }`<br>`class Loader; def self.x = 1; class << self; remove_method :x; end; end` | `[:first]` | `[:first, :sum]` | MISS |
| 6.08 | self | after: `Loader.define_singleton_method(:singleton_method_undefined) { \|_n\| CALL }`<br>`class Loader; def self.x = 1; class << self; undef_method :x; end; end` | `[:first]` | `[:first, :sum]` | MISS |
| 6.09 | self | after: `Loader.define_singleton_method(:inherited) { \|_k\| CALL }`<br>`class Child < Loader; end` | `nil` | `[:first, :sum]` | none |
| 6.10 | handed | before the class: `Object.define_singleton_method(:inherited) { \|k\| $made \|\|= k }`<br>after: `$made.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 6.11 | handed | after: `Mixin = Module.new`<br>`Mixin.define_singleton_method(:included) { \|x\| x.CALL }`<br>`Loader.include(Mixin)` | `nil` | `[:first, :sum]` | none |
| 6.12 | - | - | - | - | n/a |
| 6.13 | handed | after: `Mixin = Module.new`<br>`Mixin.define_singleton_method(:append_features) { \|x\| x.CALL }`<br>`Loader.include(Mixin)` | `nil` | `[:first, :sum]` | none |
| 6.14 | - | - | - | - | n/a |
| 6.15 | handed | after: `Mixin = Module.new`<br>`Mixin.define_singleton_method(:prepended) { \|x\| x.CALL }`<br>`Loader.prepend(Mixin)` | `nil` | `[:first, :sum]` | none |
| 6.16 | - | - | - | - | n/a |
| 6.17 | handed | after: `Mixin = Module.new`<br>`Mixin.define_singleton_method(:prepend_features) { \|x\| x.CALL }`<br>`Loader.prepend(Mixin)` | `nil` | `[:first, :sum]` | none |
| 6.18 | - | - | - | - | n/a |
| 6.19 | handed | after: `Mixin = Module.new`<br>`Mixin.define_singleton_method(:extended) { \|x\| x.CALL }`<br>`Loader.extend(Mixin)` | `nil` | `[:first, :sum]` | none |
| 6.20 | - | - | - | - | n/a |
| 6.21 | handed | after: `Mixin = Module.new`<br>`Mixin.define_singleton_method(:extend_object) { \|x\| x.CALL }`<br>`Loader.extend(Mixin)` | `nil` | `[:first, :sum]` | none |
| 6.22 | - | - | - | - | n/a |
| 6.23 | self | after: `Loader.define_singleton_method(:method_missing) { \|*_a\| CALL }`<br>`Loader.nope` | `[:first]` | `[:first, :sum]` | MISS |
| 6.24 | self | after: `Loader.define_singleton_method(:respond_to_missing?) { \|*_a\| CALL; false }`<br>`Loader.respond_to?(:nope)` | `[:first]` | `[:first, :sum]` | MISS |
| 6.25 | handed | after: `Loader.define_singleton_method(:initialize_copy) { \|o\| o.CALL }`<br>`Loader.clone` | `nil` | `[:first, :sum]` | none |
| 6.26 | self | after: `Loader.define_singleton_method(:===) { \|_o\| CALL; true }`<br>`case 1 when Loader then 1 end` | `nil` | `[:first, :sum]` | none |
| 6.27 | self | after: `Loader.define_singleton_method(:===) { \|_o\| CALL; true }`<br>`begin`<br>`  raise "x"`<br>`rescue Loader`<br>`end` | `[:first]` | `[:first, :sum]` | MISS |
| 6.28 (start) | self | after: `Loader.define_singleton_method(:exception) { \|*_a\| CALL; RuntimeError.new }`<br>`begin`<br>`  raise Loader.ancestors.first`<br>`rescue RuntimeError`<br>`end` | `[:first]` | `[:first, :sum]` | MISS |
| 6.29 (start) | self | after: `Loader.define_singleton_method(:to_s) { CALL; "m" }`<br>`"#{Loader.ancestors.first}"` | `[:first]` | `[:first, :sum]` | MISS |
| 6.30 (start) | self | after: `Loader.define_singleton_method(:hash) { CALL; 1 }`<br>`{ Loader.ancestors.first => 1 }.size` | `[:first]` | `[:first, :sum]` | MISS |
| 6.31 (start) | handed | after: `key = Object.new`<br>`key.define_singleton_method(:hash) { 7 }`<br>`key.define_singleton_method(:eql?) { \|o\| o.CALL; false }`<br>`Loader.define_singleton_method(:hash) { 7 }`<br>`{ Loader.ancestors.first => 1 }[key]` | `[:first]` | `[:first, :sum]` | MISS |
| 6.32 (start) | self | after: `Loader.define_singleton_method(:to_proc) { CALL; proc {} }`<br>`[1].each(&Loader.ancestors.first)` | `[:first]` | `[:first, :sum]` | MISS |
| 6.33 | self | in the class: `  def self.hand_block(&b) = instance_eval(&b)`<br>after: `Loader.hand_block { CALL }` | `nil` | `[:first, :sum]` | none |
| 6.34 | self | after: `Loader.module_eval { CALL }` | `nil` | `[:first, :sum]` | none |
| 6.35 (start) | self | before the class: `require "active_support/all"`<br>after: `ActiveSupport.on_load(:some_hook) { CALL }`<br>`ActiveSupport.run_load_hooks(:some_hook, Loader.ancestors.first)` | `[:first]` | `[:first, :sum]` | MISS |
| 6.36 | self | before the class: `require "active_support/all"`<br>after: `Mixin = Module.new { extend ActiveSupport::Concern; included { CALL } }`<br>`Loader.include(Mixin)` | `nil` | `[:first, :sum]` | none |
| 6.37 | handed | before the class: `require "active_support/all"`<br>`require "active_model"`<br>after: `Check = Class.new(ActiveModel::Validator) { define_method(:initialize) { \|o\| o[:class].CALL; super(o) }; def validate(*) = nil }`<br>`class Loader; include ActiveModel::Validations; validates_with Check; end` | `nil` | `[:first, :sum]` | none |
| 6.38 | - | - | - | - | n/a |
| 6.39 | self | after: `Loader.define_singleton_method(:_load) { \|_s\| CALL }`<br>`Marshal.load("\x04\bu:\vLoader\x00".b)` | `[:first]` | `[:first, :sum]` | MISS |
| 6.40 (start) | handed | after: `key = Object.new`<br>`key.define_singleton_method(:==) { \|o\| o.CALL; true }`<br>`[key].include?(Loader.ancestors.first)` | `[:first]` | `[:first, :sum]` | MISS |

## Second spellings, in no count above

| Row | Road | Form | Rule's answer | Ruby ran | Verdict |
|---|---|---|---|---|---|
| 1.01, a call between | lookup | after: `Object.const_get("Load" + "er").ancestors.first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 1.02, a call between | lookup | before the class: `require "active_support/all"`<br>after: `("Load" + "er").constantize.new.class.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.03, a call between | lookup | after: `Loader.new.singleton_class.superclass.ancestors.first.CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 2.16, filled by self | self | in the class: `  Alias = self`<br>after: `Loader::Alias.CALL` | `nil` | `[:first, :sum]` | none |
| 5.05, safe_load | lookup | before the class: `require "yaml"`<br>after: `YAML.safe_load("--- !ruby/class Loader", permitted_classes: ["Load" + "er"]).CALL` | `[:first]` | `[:first, :sum]` | MISS |
| 5.06, def in the body | self | before the class: `gem "json", "2.9.1"`<br>`require "json"`<br>in the class: `  def self.json_creatable? = true`<br>`  def self.json_create(_h) = self`<br>after: `JSON.parse('{"json_class":"Loader"}', create_additions: true).CALL` | `nil` | `[:first, :sum]` | none |
| 6.01, def on Module | self | after: `class Module; def const_missing(_n) = CALL; end`<br>`Loader::Nope` | `[:first]` | `[:first, :sum]` | MISS |
