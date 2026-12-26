# What does an attribute of ActiveModel::Attributes read as?

2026-12-23. A class with no table can declare typed attributes:

```ruby
class OrderForm
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :quantity, :integer
end
```

`OrderForm.new(quantity: "3").quantity` is `3`. sigfactory writes the reader today, so a misspelled one is refused, but its result is `untyped`. This page is the rule, and what came of building it: `Sigfactory.active_model_type_attributes = true` turns it on, and it is off by default.

## The claim

Where the conditions below hold, the reader of an attribute returns the class of its type, or nil:

| Type | The reader returns |
|---|---|
| `:integer`, `:big_integer` | `Integer?` |
| `:float` | `Float?` |
| `:decimal` with no scale, or a whole one above 0 | `BigDecimal?` |
| `:decimal` with a scale of 0 or below | `Integer?`, since `BigDecimal#round(0)` gives an `Integer` |
| `:decimal` with another scale, as 0.5 | untyped, since `round` takes the scale's own `to_int` |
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
- **C2. Every body from the reader to the class is a reviewed one.** These are `attribute`, `initialize`, `_write_attribute`, and `_default_attributes`; `AttributeSet#fetch_value`, `#write_from_user`, and `#deep_dup`; `Attribute#value`, `#type_cast`, and what makes one; and `cast`, `cast_value`, `serialize`, and `deserialize` of the type. They are the premises of the shipped contract [form_attributes](../../../verification/contracts/gems/activemodel/form_attributes/), each with its digest, and the booted app says that nothing answers ahead of one. Code that may replace one after the boot takes the types away too. The type object is of exactly a listed class, with no singleton method.
- **C3. Nothing changes the reader or the type after the boot.**
  - This is the question that `Workspace#replaced_readers` asks for a model's columns, so a form class joins its owners. It reads sent names, code in a text, modules mixed in later, and class bodies that the boot did not run.
  - What changes a reader is every class method of Active Model's modules that writes one or its type: `attribute`, `alias_attribute`, `define_attribute_method` and its plural, `attribute_method_prefix`, `_suffix`, and `_affix`, `undefine_attribute_methods`, `decorate_attributes`, and `normalizes`. A test holds this list to the class methods of the installed Active Model, so a new one fails it.
  - A text that is run and not shown, as `OrderForm.class_eval(File.read(path))` runs one, may change any attribute. It counts on a form, on a value of an unknown class, and with a plain `eval` anywhere, unless the boot ran it.
- **C4. The set of values is written only through the cast.** It is the variable `@attributes`, so the rule on written variables holds it: `Outline.writes_on` with `Receivers` says which writes can land on an object of the class, and a controller's own `@attributes` cannot. A read counts as a write here, since the set can be changed in place. So do `instance_variable_get`, `instance_variable_set`, and `instance_values` with a name that the text does not give, called or sent, and a loader that can build an object of the class.
- **C5. A writer says what the cast can read.** No text shows every object that answers `to_i`. So the writer takes the type, as a model's does, and the caller's value is checked against it.

| Type | The writer takes | A value outside it reads as |
|---|---|---|
| `:integer`, `:big_integer` | `::_ToI`, `bool`, or nil | nil |
| `:float` | `::_ToF`, `bool`, or nil | an error |
| `:decimal` | `::Numeric`, `::String`, `bool`, nil, or what answers `to_d` with a `BigDecimal` | the number at the front of its `to_s`, mostly 0 |
| `:string`, `:immutable_string` | `::_ToS` | every object has one |
| `:boolean` | `untyped` | every value gives true, false, or nil |

- **C6. Every conversion the app writes shows its class.** A cast calls `to_i`, `to_f`, `to_d`, or `to_s` on a value it does not know, and keeps the answer. So the types that call one go where a text of the app gives an object that conversion, unless every end of its def shows that it gives the class of Ruby's own. An end shows it as a literal of the class, `nil`, `super`, a `raise`, `Integer(...)` and the like, or a call of the same conversion on another object, as `def to_s = value.to_s` does. Any other end takes the types away: a method, a constant, a variable, a product. So does the name of a conversion wherever a text hands it on: a member of a `Struct`, a key of an `OpenStruct`, `attr_reader`, `define_method`, an alias. A call that makes a method, such as `define_method`, `alias_method`, `attr_reader`, or a `class_eval` of a string, counts as making each of the four unless its text shows that the name is another: a plain literal, a literal part that none of the four has, as in `define_method("#{name}?")`, or an `each` over a list of literals. The name of such a call counts too wherever a text hands it on, as `op = :alias_method` before `send(op, name, :label)` does, or puts it together from literals. Rails' macros that make a reader, such as `class_attribute` and `config_accessor`, are held as `attr_reader` is, and the name of a conversion that literals put together (`"to_" + "i"`) counts whatever takes it, since a gem may have macros of its own. A `raise`, an `Integer(...)` and its kin, and a command in backticks show the class only where no text gives that method another body, by the same rule for its name; a `raise` shows nothing in an app that names `Fiber`, whose own `raise` gives a value. An `op` that only data gives is left to the premise below. A `method_missing` with an end that is not `super` takes the types that call `to_i`, `to_f`, or `to_d`. `map(&:to_i)` and `send(:to_i)` only call one, and a `delegate` is as good as the conversion it reaches, which is read where it is written.

What C5 and C6 leave is a premise with a name: whatever reaches `new`, `assign_attributes`, `attributes=`, or a writer converts as Ruby's own classes do. Its `to_i` gives an `Integer`, its `to_f` a `Float`, its `to_d` a `BigDecimal`, and its `to_s` a `String`. The keys of `new` and `assign_attributes` are untyped, so a value whose type the checker does know passes there too. `sigfactory assumed` prints the sentence for each attribute that has a type. A model's columns stand on the same one today without saying so, and that is one question for both.

By default sigfactory takes one premise today, that no code replaces a library's value under a hidden name. This one follows the same line: what the text shows takes the type away, and only what it hides rests on the premise. It stands behind the switch, and turning the switch on by default is a decision of the owner's.

## What the build gave

Each of the 52 classes became the files of a booted app of its own, and sigfactory wrote its signatures.

| Result | Classes |
|---|---:|
| The attribute is untyped, with the place that takes the type away | 38 |
| The attribute has its type, and every value holds it | 6 |
| The type stays, and the check refuses the call that writes the value | 6 |
| The type stays on the premise | 2 |

The last two write an object whose `to_i` gives another class, and no text says so in a form that C6 reads: a `delegate`, and an `OpenStruct` of a JSON text. The checker sees an untyped value, or a `to_i` with no type.

Ten apps with ordinary code beside the form kept the type. The code was a type class of the app's own, a controller with its own `@attributes`, a class method that declares an attribute, and a method with an argument called `attribute`, among others.

A change is held by the attribute's name and not by the class. A test that declares `attribute :count, :string` below one form takes the type of `count` from every form.

## What a second review found

A review then ran 37 forms against the build. The 10 with ordinary code were right, and 27 kept a type that the reader breaks.

- In 20, the app wrote a conversion that C6 did not list as strange: `def to_i = code`, a constant, `3 * 1.5`, most bodies of `method_missing`. C6 now lists what shows the class, and all 20 are untyped.
- In 2, `OrderForm.class_eval(File.read(path))` hid its code, and in 1 the scale was 0.5. Both are untyped now.
- In 4, code run after the boot mixes a module in that the boot had loaded: `form.extend(Loud)`. A model's columns have the same hole, and one change to `Workspace#replaced_readers` closes both. **These four are still open.**

## Open

- `def to_s = name` takes the types of the `:string` attributes away, and it is common code. Where `name` is a column of type string, or the checker types it as a `String`, it shows its class, and C6 does not ask that yet.
- What `new(quantity: value)` takes stays untyped, so C5 does not check it. `new(quantiti: 1)` raises `UnknownAttributeError`. Both are one rule of their own.
- How many findings the writers give on real apps, and whether one is wrong, is to be counted before the switch is on for anyone.
