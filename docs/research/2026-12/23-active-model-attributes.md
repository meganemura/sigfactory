# What does an attribute of ActiveModel::Attributes read as?

2026-12-23. A class with no table can declare typed attributes:

```ruby
class OrderForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :quantity, :integer
end
```

`OrderForm.new(quantity: "3").quantity` is `3`. sigfactory writes the reader today, so a misspelled one is refused, but its result is `untyped`. This page is the rule on paper. No code follows it yet.

## The claim

Where the conditions below hold, the reader of an attribute returns the class of its type, or nil:

| Type | The reader returns |
|---|---|
| `:integer`, `:big_integer` | `Integer?` |
| `:float` | `Float?` |
| `:decimal` with no scale, or one above 0 | `BigDecimal?` |
| `:decimal` with a scale of 0 or below | `Integer?`, since `BigDecimal#round(0)` gives an `Integer` |
| `:boolean` | `bool?` |
| `:string`, `:immutable_string` | `String?` |

The writer still takes `untyped`, since it takes any value and casts it. Nil always stays in the type: no value given, an empty text, and a value with no number all read as nil.

The type comes from the cast and not from the declaration. 32 values, from texts and numbers to arrays, hashes, `ActionController::Parameters`, and a plain object, went through each type of Active Model 8.1.4.1. For the types in the table, the reader gave the class, nil, or an error.

`:date`, `:datetime`, `:time`, and `:binary` are left out. Their cast hands back a value it does not know: with `attribute :on, :date`, `new(on: 3).on` is `3`, and a JSON body can send that. They stay untyped, with this reason.

## The first conditions, and what they missed

The first version of this page asked who owns the reader and listed the ways to write a value with no cast. A review ran 26 classes against it, and 21 gave a value outside the type. Two take no unusual code: a decimal with `scale: 0` or `scale: -2`. The others came in by an alias, a suffix, a class's own `attribute(name)`, a module that a method mixes in, and a `Struct` with a member `to_i`. The conditions below ask what decides each question instead.

## The conditions

An attribute has a type where all four hold, for its class and for each class below it that the booted app holds.

- **B1. The reader reads its own attribute.** Its owner is a module that `generated_attribute_methods` gives. An object of the class, allocated and never initialized, gets a stand-in for `attribute` that returns a token. The reader must ask it once, for its own name, and return that token. So the reader itself answers, and an alias, a suffix, `total_was`, and `define_attribute_method(as:)` need no list. Only Active Model's generated body runs.
- **B2. What it stands on is Active Model's.** `attribute`, `initialize` of `ActiveModel::Attributes`, `_write_attribute`, and `_default_attributes` answer with Active Model's reviewed bodies. The attribute has the same result in each class below.
- **B3. The set of values changes only through a cast.**
  - No code names `@attributes`, `_default_attributes`, or `pending_attribute_modifications`, as a variable, a call, a symbol, or a text. The code is the app's, checked or not, and that of each gem's module among the ancestors.
  - No such code calls `instance_variable_set` with a name that the text does not give.
  - `attribute`, `decorate_attributes`, and `normalizes` stand in a class body or in a concern's `included` block, with no receiver but `self`.
  - A concern whose block calls one is named by its own definition and by an `include` in a class body, and nowhere else. With such a concern in the app, no mixer takes a module that the text does not name.
- **B4. The cast gives the class.**
  - The class of the type object is exactly one of the table, with Active Model's own bodies and no singleton method.
  - No text of the app gives `cast` or `cast_value`, or a conversion that this type calls (`to_i` for an integer, `to_s` for a text), as a def, a symbol, a hash key, or a text. So `Struct.new(:to_i)`, `delegate :to_i`, and `OpenStruct.new(to_i: 1)` count.
  - `map(&:to_s)` gives nothing a body, and neither does `def to_s` whose whole body is a text, so these do not count.

What replaces a reader after the boot, by a computed name or on one object, is for `Redefined` and `ClosedWorld`, as for a model.

## What the runs say

The conditions stand as code beside the review's 26 classes, one process each. 20 of the 21 wrong rows lose their type or get the right one by a condition that the row's own text or class shows. The last is a subclass with its own reader, which counts once the booted app holds it.

15 readers of three ordinary form classes, with a base class, a concern, defaults, Dirty, and an `initialize`, went through the same code. 9 have a type, and 10 values each gave none outside it. The 6 others are a reader that a subclass replaces, an alias, `age_was`, a date, an attribute with no type, and a name that the class does not have.

## Open

- A `def to_s` with another body than a text takes the type of every text attribute away. How often an app loses by that is not counted.
- `new(quantiti: 1)` raises `UnknownAttributeError`. Refusing the keyword is a rule of its own.
