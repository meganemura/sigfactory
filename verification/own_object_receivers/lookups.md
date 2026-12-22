# Ways to hold an existing module without writing its constant

## Verdict

The rule's list does not close the gap, and the rows below show why it cannot be finished.

- **Any library method may return a module.** Rows 2.16, 2.20, 2.21, and 2.23 are one alias constant, one table, and two readers. Each gem can add more under names of its own, and no list of core calls names them.
- **Any string may be code or a name.** Row 1.04 and the rows after it need no listed word in the app's text.
- **A module arrives without a call that asks for it.** In category 6 a library or the VM passes the module to the app's code as `self` or as an argument.
- **Two listed names are listed for classes only.** `ancestors` (row 2.08) and `owner` (row 3.03) also give a module.

These rows are evidence, not a proof. The count is a lower bound: it says what was found, not what exists.

## How to read the tables

- The rule's list, for any module: `constantize`, `safe_constantize`, `const_get`, `module_parent`, `module_parents`, `nesting`, `attached_object`, and anything on `ObjectSpace`. For a class also: `class`, `owner`, `superclass`, `ancestors`, `subclasses`, `descendants`.
- "On the rule's list" is yes when the last step that gives the module is a written call of a listed name. A listed name that is only a symbol, or is hidden inside a library, counts as no.
- Evidence paths with no gem name are in the CRuby 3.4.5 source. The snippets ran on Ruby 3.4.10 with the gem versions in the last lines of the run.
- Row numbers are the labels in `lookups.rb`. "ok" means the value was `equal?` to the expected module.
- `Time`, `Comparable`, and the modules of `Lib` in `lookups.rb` stand in for a library's module. Some rows only pass on a module that a container, a variable, or a library's object already holds; the input column says so.
- In category 6 the snippets put the hook on one stand-in module. An app gets the same effect by defining the hook in a mixin that the module extends, or in `Module` or `Class`. That wider form was not run.

## 1. By name

| Row | Call or mechanism | Needs as input | Evidence | On the rule's list | Snippet |
|---|---|---|---|---|---|
| 1.01 | `Object.const_get(:Time)` | a symbol or string | `object.c:2462` | yes | ok |
| 1.02 | `"Time".constantize` | a string | `activesupport-8.1.4.1/lib/active_support/core_ext/string/inflections.rb:73` | yes | ok |
| 1.03 | `"Time".safe_constantize` | a string | `activesupport-8.1.4.1/lib/active_support/core_ext/string/inflections.rb:86` | yes | ok |
| 1.04 | `Kernel#eval` of a built string | a string of code | `vm_eval.c:2022` | no | ok |
| 1.05 | `Binding#eval` of a built string | a binding and a string | `proc.c:398` | no | ok |
| 1.06 | `BasicObject#instance_eval(string)` | any object and a string | `vm_eval.c:2220` | no | ok |
| 1.07 | `Module#module_eval(string)`, `class_eval(string)` | any module and a string | `vm_eval.c:2367` | no | ok |
| 1.08 | `RubyVM::InstructionSequence.compile(string).eval` | a string of code | `iseq.c:1939` | no | ok |
| 1.09 | `ERB#result` (ERB evaluates the template text) | a template text | `lib/erb.rb:425` | no | ok |
| 1.10 | `Kernel#load` of a file the app's texts do not include (generated, or outside the app); `require` was not run | a path | `load.c:908` | no | ok |
| 1.11 | `mod.send(:remove_const, :X)` returns the removed module | a symbol | `variable.c:3336` | no | ok |
| 1.12 | `Delegator.const_missing(:Time)`, a library's own `const_missing` called as a method | a symbol | `lib/delegate.rb:60` | no | ok |
| 1.13 | `Digest(:SHA256)` | a symbol; gives classes of `Digest` only | `ext/digest/lib/digest.rb:110` | no | ok |
| 1.14 | `URI.scheme_list["HTTP"]` | a string; gives the URI scheme classes | `lib/uri/common.rb:124` | no | ok |
| 1.15 | `JSON.deep_const_get("Time")` (json 2.9.1; gone in json 3.3.1) | a string | `ext/json/lib/json/common.rb:50` | no | ok |
| 1.16 | `OptionParser.each_const("time")` | a string used as a pattern | `lib/optparse/version.rb:57` | no | ok |
| 1.17 | `OptionParser.search_const(mod, pattern) { \|owner, name, value\| }` | a module to start from and a pattern | `lib/optparse/version.rb:67` | no | ok |
| 1.18 | `Forwardable#def_delegator "Time", :itself, :clock` | the accessor as a string, compiled as code | `lib/forwardable.rb:203` | no | ok |
| 1.19 | `delegate :itself, to: "::Time"` (Active Support) | the target as a string or symbol, compiled as code | `activesupport-8.1.4.1/lib/active_support/delegation.rb:40` | no | ok |
| 1.20 | Fiddle calling the C function `rb_path2class` | a string | `variable.c:486` | no | ok |
| 1.21 | `ActiveSupport::Cache.retrieve_store_class(:memory_store)` (private, reached by `send`) | a symbol; gives the cache store classes | `activesupport-8.1.4.1/lib/active_support/cache.rb:137` | no | ok |
| 1.22 | `determine_constant_from_test_name("TimeTest") { true }` | a string | `activesupport-8.1.4.1/lib/active_support/testing/constant_lookup.rb:36` | no | ok |
| 1.23 | `DeprecatedConstantProxy.new("Old", "Time", deprecator).itself`: any call is forwarded to the constant | a string | `activesupport-8.1.4.1/lib/active_support/deprecation/proxy_wrappers.rb:175` | no | ok |
| 1.24 | `deprecate_constant "Old", "Time"`, then reading `Old` | a string | `activesupport-8.1.4.1/lib/active_support/deprecation/constant_accessor.rb:14` | no | ok |
| 1.25 | `Model.polymorphic_class_for("Time")` | a string, usually the `*_type` column | `activerecord-8.1.4.1/lib/active_record/inheritance.rb:218` | no | ok |
| 1.26 | `Model.sti_class_for("Lib::Buyer")` | a string, usually the `type` column | `activerecord-8.1.4.1/lib/active_record/inheritance.rb:194` | no | ok |
| 1.27 | `Model.compute_type("Buyer")` (protected, reached by `send`) | a string | `activerecord-8.1.4.1/lib/active_record/inheritance.rb:247` | no | ok |
| 1.28 | `reflection.klass`, for `belongs_to :buyer, class_name: "..."` | a string in the association's options, or its name | `activerecord-8.1.4.1/lib/active_record/reflection.rb:434` | no | ok |
| 1.29 | `record.entry_class`, which `delegated_type :entry` defines | a string in the `entry_type` column | `activerecord-8.1.4.1/lib/active_record/delegated_type.rb:246` | no | ok |
| 1.30 | `ActiveRecord::Migration[7.0]` | a version number; gives the compatibility classes | `activerecord-8.1.4.1/lib/active_record/migration/compatibility.rb:13` | no | ok |
| 1.31 | `ActiveJob::QueueAdapters.lookup(:async)` | a symbol; gives the adapter classes | `activejob-8.1.4.1/lib/active_job/queue_adapters.rb:134` | no | ok |
| 1.32 | `GlobalID.parse("gid://app/Model/1").model_class` | a URI string | `globalid-1.5.0/lib/global_id/locator.rb:207` | no | ok |
| 1.33 | Zeitwerk `loader.on_load { \|cpath, value, path\| }` | nothing; each autoloaded module is handed to the block | `zeitwerk-2.8.3/lib/zeitwerk/loader/callbacks.rb:88` | no | ok |
| 1.34 | the module's name cut from an exception message, then `const_get` | a rescued `NoMethodError` | `object.c:2462` | yes | ok |

## 2. From an object to its class, or between related modules

| Row | Call or mechanism | Needs as input | Evidence | On the rule's list | Snippet |
|---|---|---|---|---|---|
| 2.01 | `obj.class` | an instance | `object.c:297` | yes | ok |
| 2.02 | `nil.singleton_class` (also `true` and `false`) is the class itself | the value `nil`, `true`, or `false` | `class.c:2199` | no | ok |
| 2.03 | `obj.singleton_class.superclass` | an instance | `object.c:2230` | yes | ok |
| 2.04 | `Child.superclass` | a subclass | `object.c:2230` | yes | ok |
| 2.05 | `Base.subclasses` | the superclass | `class.c:1694` | yes | ok |
| 2.06 | `Base.descendants` | the superclass | `activesupport-8.1.4.1/lib/active_support/core_ext/class/subclasses.rb:19` | yes | ok |
| 2.07 | `obj.singleton_class.ancestors`, for a class | an instance | `class.c:1580` | yes | ok |
| 2.08 | `Thing.ancestors`, for a MODULE that is mixed in | a class that includes the module | `class.c:1580` | no (the list names `ancestors` for a class only) | ok |
| 2.09 | `Thing.included_modules` | a class that includes the module | `class.c:1512` | no | ok |
| 2.10 | `singleton.attached_object` | the module's singleton class | `class.c:1717` | yes | ok |
| 2.11 | `Inner.module_parent` | a nested module | `activesupport-8.1.4.1/lib/active_support/core_ext/module/introspection.rb:37` | yes | ok |
| 2.12 | `Inner.module_parents` | a nested module | `activesupport-8.1.4.1/lib/active_support/core_ext/module/introspection.rb:53` | yes | ok |
| 2.13 | `Module.nesting` | code written inside the module | `eval.c:344` | yes | ok |
| 2.14 | `Refinement#target` (with `Module#refinements`) | a module that refines the class | `eval.c:1419` | no | ok |
| 2.15 | `ObjectSpace.internal_class_of(obj)` | an instance | `ext/objspace/objspace.c:756` | yes | ok |
| 2.16 | another constant that holds the same class (`Lib::Alias = ::Time`) | a library's alias constant | `snippets.rb:39` | no | ok |
| 2.17 | `YAML`, which is `Psych` | a standard library's alias constant | `lib/yaml.rb:20` | no | ok |
| 2.18 | `lib.instance_variable_get(:@held)` | an object that keeps the module in a variable | `object.c:2919` | no | ok |
| 2.19 | `lib.class_variable_get(:@@held)` | a module that keeps the module in a class variable | `object.c:3008` | no | ok |
| 2.20 | reading a library's registry (`Lib::TABLE[:time]`) | a container that already holds the module | `snippets.rb:44` | no | ok |
| 2.21 | `Model.all.klass`, `relation.model` | a relation | `activerecord-8.1.4.1/lib/active_record/relation.rb:73` | no | ok |
| 2.22 | `ActiveSupport::XmlMini.backend` returns a module | nothing | `activesupport-8.1.4.1/lib/active_support/xml_mini.rb:102` | no | ok |
| 2.23 | `reflection.active_record` | an association's reflection | `activerecord-8.1.4.1/lib/active_record/reflection.rb:384` | no | ok |
| 2.24 | `obj.public_send(:class)`, and `send` with any computed name | an instance | `vm_eval.c:1328` | no (shown before) | ok |
| 2.25 | `map(&:class)` | instances | `vm_args.c:1026` | no (shown before) | ok |
| 2.26 | `group_by(&:class).keys` | instances | `enum.c:1193` | no (same cause as the row above) | ok |
| 2.27 | `obj.method(:class).call` | an instance | `proc.c:2090` | no | ok |
| 2.28 | `Kernel.instance_method(:class).bind_call(obj)` | an instance | `proc.c:2743` | no | ok |
| 2.29 | `delegate :class, to: :t, prefix: true`, then `t_class` | an instance behind a reader | `activesupport-8.1.4.1/lib/active_support/delegation.rb:21` | no | ok |
| 2.30 | `alias_method :kind, :class`, then `obj.kind` | an instance | `vm_method.c:2378` | no | ok |
| 2.31 | `obj.instance_eval("self.cl" + "ass")` | an instance and a string | `vm_eval.c:2220` | no | ok |

## 3. From a Method, Proc, Binding, TracePoint, or exception

| Row | Call or mechanism | Needs as input | Evidence | On the rule's list | Snippet |
|---|---|---|---|---|---|
| 3.01 | `Method#receiver` | a Method of the module's singleton | `proc.c:1934` | no | ok |
| 3.02 | `Method#owner`, for a class | a Method of an instance | `proc.c:1999` | yes | ok |
| 3.03 | `UnboundMethod#owner`, for a MODULE | a Method whose def is in the module | `proc.c:1999` | no (the list names `owner` for a class only) | ok |
| 3.04 | `proc.binding.receiver` | a Proc written in the module's own method | `proc.c:638` | no | ok |
| 3.05 | `binding.receiver` | a Binding from the module | `proc.c:638` | no | ok |
| 3.06 | `binding.eval("self")` | a Binding from the module | `proc.c:398` | no | ok |
| 3.07 | `method.to_proc.binding.receiver` | a Method of the module's singleton | `proc.c:3549` | no | ok |
| 3.08 | `binding.local_variable_get(:held)` | a Binding with a local that holds the module | `proc.c:525` | no | ok |
| 3.09 | `NoMethodError#receiver` | a rescued error of a call on the module | `error.c:2740` | no | ok |
| 3.10 | `NameError#receiver` | a rescued error of a missing constant under the module | `error.c:2740` | no | ok |
| 3.11 | `FrozenError#receiver` | a rescued error of a write to a frozen module | `error.c:2341` | no | ok |
| 3.12 | `$!.class`, for an exception class | a rescued error | `object.c:297` | yes | ok |
| 3.13 | `NoMatchingPatternKeyError#matchee` | a failed pattern match on a hash that holds the module | `error.c:2875` | no | ok |
| 3.14 | `UncaughtThrowError#tag` | an uncaught `throw` with the module as its tag | `vm_eval.c:2437` | no | ok |
| 3.15 | `TracePoint#self` | a call of a method of the module while a trace is on | `vm_trace.c:1000` | no | ok |
| 3.16 | `TracePoint#defined_class` | a call of an instance method of the module while a trace is on | `vm_trace.c:974` | no | ok |
| 3.17 | `TracePoint#binding.receiver` | as above | `vm_trace.c:981` | no | ok |
| 3.18 | `TracePoint#return_value` | any call that returns the module while a trace is on | `vm_trace.c:1006` | no | ok |
| 3.19 | the sixth argument of `set_trace_func`'s proc | any call while the trace is on | `vm_trace.c:753` | no | ok |
| 3.20 | the module's name cut from `Thread::Backtrace::Location#label`, then `const_get` | a backtrace through the module | `vm_backtrace.c:205` | yes | ok |

## 4. By enumeration

| Row | Call or mechanism | Needs as input | Evidence | On the rule's list | Snippet |
|---|---|---|---|---|---|
| 4.01 | `ObjectSpace.each_object(Class)` | nothing | `gc.c:1613` | yes | ok |
| 4.02 | `ObjectSpace.reachable_objects_from(obj)` | an instance | `ext/objspace/objspace.c:644` | yes | ok |
| 4.03 | `Object.constants` then `const_get` | nothing | `variable.c:3497` | yes | ok |
| 4.04 | `Module.used_modules` | a file that calls `using` | `eval.c:1624` | no | ok |
| 4.05 | `Module.used_refinements` then `target` | a file that calls `using` | `eval.c:1675` | no | ok |
| 4.06 | `Object.subclasses` | nothing | `class.c:1694` | yes | ok |
| 4.07 | `ActiveSupport::DescendantsTracker.subclasses(base)` | the superclass | `activesupport-8.1.4.1/lib/active_support/descendants_tracker.rb:98` | yes | ok |
| 4.08 | `instance_variables` then `instance_variable_get` | an object that keeps the module in a variable | `object.c:2919` | no | ok |

## 5. By deserialization

| Row | Call or mechanism | Needs as input | Evidence | On the rule's list | Snippet |
|---|---|---|---|---|---|
| 5.01 | `Marshal.load`, type `c` (class) | bytes that name the class | `marshal.c:2285` | no (shown before) | ok |
| 5.02 | `Marshal.load`, type `m` (module) | bytes that name the module | `marshal.c:2297` | no (same cause) | ok |
| 5.03 | `YAML.unsafe_load`, tag `!ruby/class` | a text that names the class | `ext/psych/lib/psych/visitors/to_ruby.rb:93` | no (shown before) | ok |
| 5.04 | `YAML.unsafe_load`, tag `!ruby/module` | a text that names the module | `ext/psych/lib/psych/visitors/to_ruby.rb:93` | no (same cause) | ok |
| 5.05 | `YAML.load(text, permitted_classes: ["Time"])`, the safe loader | a text, and the name in the permitted list | `ext/psych/lib/psych/class_loader.rb:76` | no | ok |
| 5.06 | `JSON.parse(text, create_additions: true)`: the named class is `self` in its `json_create` (json 2.9.1; json 3.3.1 refuses the option) | a text that names a class with `json_create` | `ext/json/parser/parser.c:1059` | no | ok |
| 5.07 | `ActiveJob::Arguments.deserialize`, through `ModuleSerializer`: a job enqueued with a class as an argument gets it back | a serialized job | `activejob-8.1.4.1/lib/active_job/serializers/module_serializer.rb:12` | no | ok |
| 5.08 | `PStore`, `transaction { \|s\| s[:k] }` | a store file | `lib/pstore.rb:722` | no | ok |
| 5.09 | `MessageVerifier#verify` with `serializer: Marshal` | a signed message | `activesupport-8.1.4.1/lib/active_support/messages/codec.rb:40` | no | ok |
| 5.10 | `cache.read(key)` (MemoryStore) | a cached module | `activesupport-8.1.4.1/lib/active_support/cache/memory_store.rb:68` | no | ok |
| 5.11 | `ActiveRecord::Coders::YAMLColumn#load` with `unsafe_load: true` (what `serialize :x, coder: YAML` uses) | a column's text | `activerecord-8.1.4.1/lib/active_record/coders/yaml_column.rb:35` | no | ok |

## 6. As `self` or an argument of a method that the VM or a library calls

No row here is on the rule's list. Rows 6.01 to 6.32, 6.39, and 6.40 are calls that the VM or a core method makes. In the other rows a library runs the app's block or method on the module.

| Row | Hook | Who is `self` | Which argument is a module | What triggers it | Evidence | Snippet |
|---|---|---|---|---|---|---|
| 6.01 | `const_missing(name)` | the module whose constant is missing | none | a missing constant is read under it | `variable.c:2361` | ok |
| 6.02 | `const_added(name)` | the module that gets the constant | none | a constant, class, or module is defined in it | `variable.c:3624` | ok |
| 6.03 | `method_added(name)` | the module that gets the method | none | `def`, `define_method`, `attr_*`, `alias` in it | `vm_method.c:1226` | ok |
| 6.04 | `method_removed(name)` | the module that loses it | none | `remove_method` | `vm_method.c:1676` | ok |
| 6.05 | `method_undefined(name)` | the module | none | `undef`, `undef_method` | `vm_method.c:1906` | ok |
| 6.06 | `singleton_method_added(name)` | the module that has the singleton | none | `def self.x` in it | `vm_method.c:1220` | ok |
| 6.07 | `singleton_method_removed(name)` | the module | none | `singleton_class.remove_method` | `vm_method.c:1708` | ok |
| 6.08 | `singleton_method_undefined(name)` | the module | none | `singleton_class.undef_method` | `vm_method.c:1930` | ok |
| 6.09 | `inherited(subclass)` | the superclass | (row is about `self`) | `class X < Y`, `Class.new(Y)` | `class.c:973` | ok |
| 6.10 | `inherited(subclass)` | the superclass | the new subclass | as above | `class.c:973` | ok |
| 6.11 | `included(base)` | the mixin | `base`, the module that includes it | `include` | `eval.c:1224` | ok |
| 6.12 | `included(base)` | the mixin | (row is about `self`) | `include` | `eval.c:1224` | ok |
| 6.13 | `append_features(base)` | the mixin | `base` | `include` | `eval.c:1223` | ok |
| 6.14 | `append_features(base)` | the mixin | (row is about `self`) | `include` | `eval.c:1223` | ok |
| 6.15 | `prepended(base)` | the mixin | `base` | `prepend` | `eval.c:1281` | ok |
| 6.16 | `prepended(base)` | the mixin | (row is about `self`) | `prepend` | `eval.c:1281` | ok |
| 6.17 | `prepend_features(base)` | the mixin | `base` | `prepend` | `eval.c:1280` | ok |
| 6.18 | `prepend_features(base)` | the mixin | (row is about `self`) | `prepend` | `eval.c:1280` | ok |
| 6.19 | `extended(obj)` | the mixin | `obj`, when a module is extended | `extend` | `eval.c:1838` | ok |
| 6.20 | `extended(obj)` | the mixin | (row is about `self`) | `extend` | `eval.c:1838` | ok |
| 6.21 | `extend_object(obj)` | the mixin | `obj`, when a module is extended | `extend` | `eval.c:1837` | ok |
| 6.22 | `extend_object(obj)` | the mixin | (row is about `self`) | `extend` | `eval.c:1837` | ok |
| 6.23 | `method_missing(name, ...)` | the module that got the call | none | an unknown method is called on it | `vm_insnhelper.c:4426` | ok |
| 6.24 | `respond_to_missing?(name, all)` | the module that was asked | none | `respond_to?` | `vm_method.c:2850` | ok |
| 6.25 | `initialize_copy(orig)` | the copy | `orig`, the module that was copied | `dup` or `clone` of a module | `object.c:691` | ok |
| 6.26 | `===(obj)` | the module in the `when` | none | `case obj when mod` | `vm_insnhelper.c:2488` | ok |
| 6.27 | `===(error)` | the class or module in the `rescue` | none | an exception reaches `rescue mod` | `vm_insnhelper.c:2488` | ok |
| 6.28 | `exception(message)` | the exception class | none | `raise SomeError` | `eval.c:888` | ok |
| 6.29 | `to_s` | the module | none | the module is interpolated in a string | `vm_insnhelper.c:6063` | ok |
| 6.30 | `hash` | the module | none | the module is a hash key | `hash.c:220` | ok |
| 6.31 | `eql?(other)` | the app's own key | `other`, the module | a lookup in a hash where a module is a key with the same hash value | `object.c:192` | ok |
| 6.32 | `to_proc` | the module | none | `&mod` in a call | `vm_args.c:1026` | ok |
| 6.33 | a block that a library runs with `instance_eval` or `instance_exec` | the module | the block's first parameter with `instance_eval` | the app hands a block to a library method | `vm_eval.c:2148` | ok |
| 6.34 | a block given to `class_eval` or `module_eval` | the module | the block's first parameter | the same | `vm_eval.c:2367` | ok |
| 6.35 | a block given to `ActiveSupport.on_load(:active_record)` | the class the library passes, such as `ActiveRecord::Base` | the same class, with `yield: true` | the library runs its load hooks | `activesupport-8.1.4.1/lib/active_support/lazy_load_hooks.rb:97` | ok |
| 6.36 | the `included do` block of `ActiveSupport::Concern` | the class that includes the concern | none | `include`, by the app or by a library | `activesupport-8.1.4.1/lib/active_support/concern.rb:138` | ok |
| 6.37 | `initialize(options)` of a validator (`options[:class]`) | the validator | `options[:class]`, the model | `validates`, `validates_with` | `activemodel-8.1.4.1/lib/active_model/validations/with.rb:90` | ok |
| 6.38 | a method of a mixin that a module extends | the module | none | a call of the mixin's method on the module | `eval.c:1789` | ok |
| 6.39 | `_load(data)` | the class named in the bytes | none | `Marshal.load` | `marshal.c:2191` | ok |
| 6.40 | `==(other)` | the app's own object | `other`, the module | `Array#include?` with the module as its argument | `object.c:179` | ok |

## Output of the run

```
1.01: ok
1.02: ok
1.03: ok
1.04: ok
1.05: ok
1.06: ok
1.07: ok
1.08: ok
1.09: ok
1.10: ok
1.11: ok
1.12: ok
1.13: ok
1.14: ok
1.15: ok
1.16: ok
1.17: ok
1.18: ok
1.19: ok
1.20: ok
1.21: ok
1.22: ok
DEPRECATION WARNING: Old is deprecated! Use Time instead. (called from block in <main> at snippets.rb:168)
1.23: ok
1.24: ok
1.25: ok
1.26: ok
1.27: ok
1.28: ok
1.29: ok
1.30: ok
1.31: ok
1.32: ok
1.33: ok
1.34: ok
2.01: ok
2.02: ok
2.03: ok
2.04: ok
2.05: ok
2.06: ok
2.07: ok
2.08: ok
2.09: ok
2.10: ok
2.11: ok
2.12: ok
2.13: ok
2.14: ok
2.15: ok
2.16: ok
2.17: ok
2.18: ok
2.19: ok
2.20: ok
2.21: ok
2.22: ok
2.23: ok
2.24: ok
2.25: ok
2.26: ok
2.27: ok
2.28: ok
2.29: ok
2.30: ok
2.31: ok
3.01: ok
3.02: ok
3.03: ok
3.04: ok
3.05: ok
3.06: ok
3.07: ok
3.08: ok
3.09: ok
3.10: ok
3.11: ok
3.12: ok
3.13: ok
3.14: ok
3.15: ok
3.16: ok
3.17: ok
3.18: ok
3.19: ok
3.20: ok
4.01: ok
4.02: ok
4.03: ok
4.04: ok
4.05: ok
4.06: ok
4.07: ok
4.08: ok
5.01: ok
5.02: ok
5.03: ok
5.04: ok
5.05: ok
5.06: ok
5.07: ok
5.08: ok
5.09: ok
5.10: ok
5.11: ok
6.01: ok
6.02: ok
6.03: ok
6.04: ok
6.05: ok
6.06: ok
6.07: ok
6.08: ok
6.09: ok
6.10: ok
6.11: ok
6.12: ok
6.13: ok
6.14: ok
6.15: ok
6.16: ok
6.17: ok
6.18: ok
6.19: ok
6.20: ok
6.21: ok
6.22: ok
6.23: ok
6.24: ok
6.25: ok
6.26: ok
6.27: ok
6.28: ok
6.29: ok
6.30: ok
6.31: ok
6.32: ok
6.33: ok
6.34: ok
6.35: ok
6.36: ok
6.37: ok
6.38: ok
6.39: ok
6.40: ok
ruby 3.4.10, json 2.9.1, psych 5.2.2, activesupport 8.1.4.1, activerecord 8.1.4.1, activejob 8.1.4.1, zeitwerk 2.8.3, globalid 1.5.0
144 ok, 0 not ok
```

## Count

| Category | Rows | On the list | Not on the list |
|---|---|---|---|
| 1 | 34 | 4 | 30 |
| 2 | 31 | 11 | 20 |
| 3 | 20 | 3 | 17 |
| 4 | 8 | 5 | 3 |
| 5 | 11 | 0 | 11 |
| 6 | 40 | 0 | 40 |
| Total | 144 | 23 | 121 |

Rows whose snippet did not run or did not confirm: none.
