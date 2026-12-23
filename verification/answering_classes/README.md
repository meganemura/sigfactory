# Calls on a class that answers names no signature holds

`calls.rb` has 88 calls that run on such a class (or beside one) and 29 misspelled ones that raise. Each is a module of its own in a booted copy of the shop, and is run as well as checked. It asks a checkout two things: is a call that runs reported, and is a misspelled one still said?

```bash
BUNDLE_GEMFILE=<checkout>/Gemfile SIGFACTORY=<checkout> SHOP=<booted copy of test/fixture/shop> bundle exec ruby calls.rb <new folder>
```

| | main 89a7d7637 | 330da0588 |
|---|---:|---:|
| runs, and is reported | 71 | 18 |
| raises, and is said | 29 | 27 |

A checkout takes about 25 seconds. `ONLY=to_proc,options` runs some.

## What is left at 330da0588

1. **A block-pass of the name** (`to_proc*`, 5 calls). `rows.map(&:total)` on a delegator says `Cannot pass a value of type ::Proc as a block-pass-argument of type ^(Row) -> …`, another diagnostic with the same cause. The call `rows.map { _1.total }` is quiet.
2. **A library's class that answers any name** (`options*`, 4). `ActiveSupport::OrderedOptions`, `InheritableOptions`, `Rails.configuration.planned = 3`. The booted app knows who owns `method_missing` of the class.
3. **A union where the other class has the name** (`in_union_known`, `union_with_model`). `[Row.new(order), Order.first!].map { _1.total }`: every member either declares the name or may answer it.
4. **A module that extends itself** (`module_extend_self`).
5. Not of this rule: a `def` in an `included do` block, or in a one-line `class_methods do` body, is "not declared in RBS" (4), and `define_method(:to_s) { super() }` stops Steep, which the tool says (2).

## What it no longer says and should

`ActiveModel::AttributeMethods` answers the names that `attributes` gives, so a class with no method `attributes` answers none but its declared ones. A class with `include ActiveModel::Dirty` and no `attributes` loses its misspelled names (`dirty`, `attribute_methods`).

## One class can stop the whole command

This is on main, apart from the rule. `Reflect` asks every class of the app `respond_to?(:_helpers)`, which runs the class's own `respond_to_missing?`:

```ruby
class Settings
  VALUES = { "host" => "a" }.freeze
  class << self
    def method_missing(name, *) = VALUES[name.to_s]
    def respond_to_missing?(*) = true
  end
end
```

`Settings._helpers` is nil, `nil.ancestors` raises, and `sigfactory rbs` and `sigfactory check` write nothing for the whole app. `VALUES.fetch` and `delegate_missing_to :current` with an empty table do the same. `singleton_class.method_defined?(:_helpers)` asks without running the app's code.
