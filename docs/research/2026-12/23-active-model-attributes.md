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

Nil always stays in the type: no value given, an empty text, and a value with no number all read as nil.

The type comes from the cast and not from the declaration. 32 values, from texts and numbers to arrays, hashes, `ActionController::Parameters`, and a plain object, went through each type of Active Model 8.1.4.1. For the types in the table, the reader gave the class, nil, or an error.

`:date`, `:datetime`, `:time`, and `:binary` are left out. Their cast hands back a value it does not know: with `attribute :on, :date`, `new(on: 3).on` is `3`, and a JSON body can send that. They stay untyped, with this reason.

## Two versions that did not hold

The first version asked who owns the reader and listed the ways to write a value with no cast. A review ran 26 classes against it, and 21 gave a value outside the type. Two take no unusual code: a decimal with `scale: 0` or `scale: -2`.

The second asked the reader itself what it reads, and looked for names in the app's code. It stopped those 26. A second set of 26 found 23 values outside the type, and it kept the type of 20. A name sent as a symbol, a computed name, and an object whose `method_missing` answers `to_i` all get past a list of names. The review kept its question to the reader (C1) and gave a condition for each of the other families.

## The conditions

An attribute has a type where all of these hold, for its class and for each class below it that the booted app holds.

- **C1. The reader reads its own attribute.** Its owner is a module that `generated_attribute_methods` gives, and its body is in a file of Active Model, so asking runs no code of the app. An object of the class, allocated and never initialized, gets a stand-in for `attribute` that returns a token. The reader must ask it once, for its own name, and return that token.
- **C2. Every body from the reader to the class is a reviewed one.** These are `attribute`, `initialize`, `_write_attribute`, and `_default_attributes`; `AttributeSet#fetch_value`, `#write_from_user`, and `#deep_dup`; `Attribute#value`, `#type_cast`, and what makes one; and `cast`, `cast_value`, `serialize`, and `deserialize` of the type. Each is a premise with its digest, as in a shipped contract, and the booted app says that nothing answers ahead of it. The type object is of exactly a listed class, with no singleton method.
- **C3. Nothing changes the reader or the type after the boot.**
  - This is the question that `Workspace#replaced_readers` asks for a model's columns, so a form class joins its owners. It reads sent names, code in a text, modules mixed in later, and class bodies that the boot did not run.
  - What changes a reader is every class method of Active Model's modules that writes one or its type: `attribute`, `alias_attribute`, `define_attribute_method` and its plural, `attribute_method_prefix`, `_suffix`, and `_affix`, `undefine_attribute_methods`, `decorate_attributes`, and `normalizes`. A test holds this list to the class methods of the installed Active Model, so a new one fails it.
- **C4. The set of values is written only through the cast.** It is the variable `@attributes`, so the rule on written variables holds it: `Outline.writes_on` with `Receivers` says which writes can land on an object of the class, and a controller's own `@attributes` cannot. A read counts as a write here, since the set can be changed in place. So do `instance_variable_get`, `instance_variable_set`, and `instance_values` with a name that the text does not give, called or sent, and a loader that can build an object of the class.
- **C5. A writer says what the cast can read.** No text shows every object that answers `to_i`. So the writer takes the type, as a model's does, and the caller's value is checked against it.

| Type | The writer takes | A value outside it reads as |
|---|---|---|
| `:integer`, `:big_integer` | `::_ToI`, `bool`, or nil | nil |
| `:float` | `::_ToF`, `bool`, or nil | an error |
| `:decimal` | `::Numeric`, `::String`, `bool`, nil, or what answers `to_d` with a `BigDecimal` | the number at the front of its `to_s`, mostly 0 |
| `:string`, `:immutable_string` | `::_ToS` | every object has one |
| `:boolean` | `untyped` | every value gives true, false, or nil |

What C5 leaves is a premise with a name: an untyped value that reaches a writer, or `new`, converts as Ruby's own classes do. A model's columns stand on the same one today without saying so.

## Open

- What `new(quantity: value)` takes stays untyped, so C5 does not check it. `new(quantiti: 1)` raises `UnknownAttributeError`. Both are one rule of their own.
- How many findings the writers give on real apps, and whether one is wrong, is to be counted before the switch is on for anyone.
