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
| `:decimal` | `BigDecimal?` |
| `:boolean` | `bool?` |
| `:string`, `:immutable_string` | `String?` |

The writer still takes `untyped`, since it takes any value and casts it. Nil always stays in the type: no value given, an empty text, and a value with no number all read as nil.

The type comes from the cast and not from the declaration. 32 values, from texts and numbers to arrays, hashes, `ActionController::Parameters`, and a plain object, went through each type of Active Model 8.1.4.1. For the types in the table, the reader gave the class, nil, or an error.

`:date`, `:datetime`, `:time`, and `:binary` are left out. Their cast hands back a value it does not know: with `attribute :on, :date`, `new(on: 3).on` is `3`, and a JSON body can send that. They stay untyped, with this reason.

## The conditions

- **A1.** The booted app holds the class, a file of the app defines it, `ActiveModel::Attributes` is among its ancestors, and it is no Active Record class.
- **A2.** The reader is the one Active Model generated: its owner is the module that `generated_attribute_methods` gives for the class or a class above it. A `def quantity` of the app, or a module included later, answers in its place otherwise.
- **A3.** The class of the type object is exactly one of the table. An app's subclass can cast to anything. `cast`, `cast_value`, `serialize`, and `deserialize` on it are Active Model's own.
- **A4.** `attribute`, `_write_attribute`, `initialize`, and `initialize_dup` of `ActiveModel::Attributes`, and the bodies they stand on in `ActiveModel::Attribute` and `ActiveModel::AttributeSet`, are the reviewed ones. A default goes through the cast too, a proc's value included.
- **A5.** No code of the app names `@attributes`, as a variable or as a name in a symbol or a text. `@attributes.write_cast_value("quantity", "raw")` puts a value in with no cast.
- **A6.** Each class below it that the booted app holds gives the attribute a type with the same result. `Class.new(OrderForm) { attribute :quantity, :string }` reads a `String`.
- **A7.** No code that runs after the boot declares an attribute: a call of `attribute` or `decorate_attributes` counts only as a statement of a class body, or of a concern's `included` block. `OrderForm.attribute(:quantity, :string)` in a method changes the type for every later object.
- **A8.** No code that runs after the boot gives the reader another body, which `Redefined` and `ClosedWorld` already say for models.
- **A9.** The app's code defines no `to_i`, `to_f`, `to_d`, or `to_s` that the cast may call: a definition of the name on any class takes away the types whose cast calls it. `def to_i = "i"` on an object that the app hands to a writer comes back as `"i"`.

## Open

- Whether A5 and A7 miss a way to write a value with no cast, or to change a type late.
- Whether A9 costs too much for texts, since `def to_s` is common. One way out is to count only a `to_s` that nothing shows to return a `String`.
- `new(quantiti: 1)` raises `UnknownAttributeError`. Refusing the keyword is a rule of its own.
