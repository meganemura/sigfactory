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

## Dates and times

`date_values.rb` gives 21 kinds of value to a `date`, a `datetime`, and a `time` attribute. Each hands back what it does not know, so `3` reads 3 and `true` reads `true`, on a model with time zones as well as without. A number is not lost at the next read either: SQLite keeps the 3 in a `date` column, and a record loaded again reads 3.

So a date is not like an integer. An integer attribute goes wrong for an object whose `to_i` gives no `Integer`, which no JSON text makes. A date goes wrong for a plain number, and `starts_at: payload["timestamp"]` is ordinary code. A premise that says "values convert as the classes of Ruby do" covers the first and not the second.

`date_writes.rb` asks by which calls the number gets in. 37 of 39 entries leave it in a `datetime` column, and it is there when SQLite loads the record again. No list of write methods holds them: `where(at: v).new`, `find_or_create_by(at: v)`, `create_with(at: v)`, a scope, `attribute :at, default: v`, and `normalizes :at` put a value in, and none of them is a write by its name.

So the question is about the name of the attribute and the value beside it, and not about the method.

- **The name stands in the code with a value**, as a key, or as a symbol or a string with a value after it, or as `at=`. The type stands where the checker types that value as nil, a text, or a time. An untyped value and a number take it away, in a `where` and a declaration too. A name with no value, as in `order(:at)` or `pluck(:at)`, says nothing. A range of two values that differ sets nothing in `where`, and a range of one value does.
- **The name does not stand in the code**: a hash with unspelled keys, `record[key] = v`, `public_send("#{key}=", v)`, `from_json`, rows of `insert_all`, and the attributes of a nested record. The type goes for every date and time of the model that the receiver can be.
- **The value was never in Ruby**: a row that SQL wrote on SQLite, or a YAML fixture. A database with a real type for a date refuses the number. SQLite takes it.


## An object that converts itself

The cast of an integer, a float, a decimal, and a string attribute calls `to_i`, `to_f`, `to_d`, or `to_s` on an object it does not know. So an untyped value can bring its own answer. `conversions.rb` writes 33 objects to a form's attributes and reads each back.

An object of Ruby's own and an object of a library leave the attribute's class or nil, or the write raises. A Nokogiri builder is the one exception: it answers every name with a node. What gives a wrong value besides it is the app's own code, or a key of outside data that has the name of a conversion.

So most of the question can be asked, and is no premise.

- **The booted app says who defines a conversion.** In the shop, few bodies outside Ruby's C code define `to_i`, `to_f`, or `to_d`: those of Active Support, of the decimal and date libraries, of a tool, and the forwards of a delegator. Each is a reviewed body, or the type goes.
- **The texts say where the app names one**: a def, a symbol, a key, or a member called `to_i`, in tests and scripts too. The type of the attributes with that cast stands only where the checker types that answer as the class or nil. A call of `to_i` says nothing, and neither does `&:to_i`.
- **A `method_missing` of the app's own** answers for a conversion that its class does not define. The type stands where its answer for that name is the class or nil.
- **What no text shows** is a key called `to_i` in outside data that becomes an `OpenStruct` or the like. A text that names such a class and gives it keys that are not spelled is in plain sight, so the type can go there.

The same holds for the attributes of a model, since they use the same casts. Campfire's own code has no such def, no `method_missing`, and no `OpenStruct`. The other targets are not counted here.


## The next version of the rule

The rule was written again on the four questions, with the reader asked through a stand-in for `attribute`, and its text stopped every row of `ways.rb`. `second_ways.rb` runs 26 classes made against that text: 23 give a value outside the type, and the rule as written kept the type of 21 of them. They fall in four families, and each has one condition.

- **A declaration is found by its name, so another name gets past.** `alias_attribute` and `define_attribute_method(as:)` in a method, `send(:attribute, ...)`, `send(:include, part)`, a text that `class_eval` runs, and a class body in a file that the boot does not load, such as a test's subclass with `attribute :quantity, :string`. The condition: take the class methods that change what a class reads from Active Model's own modules, read their names as every name of a method is read, sent ones included, and let a class body count as done only where the boot ran it.
- **The set of values comes by a name the text does not give.** `instance_variable_get` counts like `instance_variable_set`, both also when sent, and so does `instance_values`, whose key is `"attributes"`.
- **A body of Active Model between the reader and the class is another one.** `AttributeSet#fetch_value` and `Attribute#value`, and `deserialize` where the class is dirty tracked, since `changes_applied` reads each value again through it. The condition: every body from the reader to the class is a premise on a reviewed body, as in the shipped contracts.
- **A conversion that no text spells.** `method_missing`, a computed name in `define_method`, the keys of a JSON text in an `OpenStruct`, the columns of a list in `Struct.new`, and a settings object of Active Support, which answers `to_i` with the value of that key. No list of texts closes this one. A model's column has the same cast, and there the type of its writer carries the question: `coupon_id=` takes `::Integer?`. A form's writer that takes `untyped` gives it to nobody. A writer that takes what answers `to_i` with an `Integer` (`::_ToI` of the core signatures, with `bool` and nil) says it, and then no text about `to_i` or `to_s` has to take a type away.

## The rule as built

The rule is built behind a switch that is off by default, with a sixth condition: where a text of the app plainly gives an object a `to_i`, `to_f`, `to_d`, or `to_s` of another kind, the types whose cast calls it go. On 04c6d857e the 52 classes above give what its page says, and `built_ways.rb` runs 37 more forms and 6 cases on a model in copies of the shop. In the 27 new forms the type stays and the reader gives another class. The 10 forms with ordinary code keep a right type, with no line refused. They have four causes.

- **The sixth condition lists what is strange, so what it does not know passes** (20 forms). `def to_i = code`, a constant, a local, `3 * 1.5`, `rescue "none"`, `"raw".freeze`, `send(:define_method, :to_i)`, the alias of `def_delegator`, and most bodies of `method_missing`. Turned round it closes: a conversion that the app writes, by a def, a member, or a name handed to a call, takes the types away unless every end shows its class. An end shows it as a literal of the class, nil, `super`, `Integer(...)` and the like, a call of the same conversion on another object, a column of that type, or what the checker types so. A `method_missing` of the app's own takes away the types that call a conversion its class does not define. The shop has one such def, `def to_s = value.to_s`, which shows its class. Campfire has none, and no `method_missing`.
- **A module mixed in later** (4 forms, and 4 cases on a model). `form.extend(Loud)` in a method, where the boot loaded the file of `Loud`. The def is old and the mixing is new, and only the def was asked. A model's column has the same gap on main, with the default settings.
- **Code from a file** (2 forms). `OrderForm.class_eval(File.read(path))` names the class and hides the code. A text that is run and not shown may change any attribute of the class it names, or of every form where it names none. A model has this gap too, and the same with `Coupon.define_method(name)`.
- **A scale that is no whole number** (1 form). `scale: 0.5` rounds to an `Integer`. The type is known for nil, false, and an `Integer`.

```bash
bin/rails runner verification/attribute_values/conversions.rb   # by its full path
bin/rails runner verification/attribute_values/date_writes.rb   # in an app on SQLite, by its full path
BUNDLE_GEMFILE=<an app with Active Model 8.1>/Gemfile bundle exec ruby verification/attribute_values/ways.rb
BUNDLE_GEMFILE=<the same>/Gemfile bundle exec ruby verification/attribute_values/second_ways.rb
SHOP_ROOT=$PWD/test/fixture/shop bundle exec bin/probe verification/attribute_values/model_shop_cases.rb
SIGFACTORY=<a checkout of the rule> ruby verification/attribute_values/built_ways.rb <a copy of the shop with its bundle and database> <an empty folder>
```
