# What a declared attribute reads as

A rule on paper types the reader of an attribute of `ActiveModel::Attributes`, on a class with no table, from the attribute's type: `:integer` reads `Integer?`, `:decimal` reads `BigDecimal?`, and so on. No code follows it yet.

- `ways.rb` runs 26 classes on Active Model 8.1.4.1 and says which give a value outside the type: 21 do. Two of them take no unusual code: `attribute :price, :decimal, scale: 0` reads an `Integer`, since `BigDecimal#round(0)` is one, and so does a scale below 0.
- `model_shop_cases.rb` asks the same of a model, where the types are written today, with inference off as well. On main e8c48833, 3 of 4 give a wrong type with both checkers: a decimal with `scale: 0`, `alias_attribute` with the name of another column, and a model's own `_read_attribute`. A column `decimal(10, 0)` is right: Rails gives it another type class.

## What the reader stands on

A generated reader is `self.attribute("quantity")`, which is `@attributes.fetch_value("quantity")`, which casts what was written with the attribute's type. So the type of the reader holds where four things do, each asked of what decides it and not of a list of forms:

1. **The reader is its own attribute's.** The module that holds the generated readers also holds what a suffix, a prefix, `alias_attribute`, and `define_attribute_method(as:)` generate, so the owner does not say it. The booted class does: exactly one pair of a pattern and an attribute gives the name, and it is no alias.
2. **What it calls on self is Active Model's.** `attribute`, `initialize`, and `_default_attributes` answer from Active Model for the class and for each class below it, and so does the reader itself. A module of a gem among the ancestors counts like the app's code.
3. **The set of values changes only through a cast.** Three names reach it: `@attributes`, `_default_attributes`, and `pending_attribute_modifications`. Nothing but Active Model's reviewed bodies names them, in the app or in a gem's module among the ancestors. `instance_variable_set` with a name that the text does not give counts, since code that copies an object's variables carries another class's set over. After the boot, `attribute`, `decorate_attributes`, and `normalizes` change the types, and a concern whose `included` block calls one counts where a method mixes it in.
4. **The cast gives the class.** The type's options are part of it: a decimal reads `BigDecimal?` with no scale or one above 0, and `Integer?` with one of 0 or below. `cast` and `cast_value` belong to the names that nothing may define on a type after the boot, beside `to_i`, `to_f`, `to_d`, and `to_s`. A member gives such a name too: `Struct.new(:to_i)`, `Data.define(:to_s)`, and a key of an `OpenStruct` are not among the definitions `Redefined` reads.

```bash
BUNDLE_GEMFILE=<an app with Active Model 8.1>/Gemfile bundle exec ruby verification/attribute_values/ways.rb
SHOP_ROOT=$PWD/test/fixture/shop bundle exec bin/probe verification/attribute_values/model_shop_cases.rb
```
