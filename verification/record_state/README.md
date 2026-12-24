# The state of a record, a request's verb, `presence` and `in?`

The rules under test write `bool` for `new_record?`, `destroyed?`, `readonly?`, `marked_for_destruction?` and for `get?` of a request, `self?` for `presence`, and `bool` for `in?` of a collection. `forms.rb` has a form of the shop a name.

- Real values, in a booted copy of the shop: `CHECKOUT=<checkout> bin/rails runner real.rb`.
- The type written: `CHECKOUT=<checkout> FORMS=<this folder> ONLY=<name> bundle exec bin/probe --checker scarp <a folder with p_cases.rb>`, one form a shop. Each form states `:odd`, so HOLE means that a type was written: compare it with the real value.

At commit e403aa571, `bool` is written and Rails gives nil for a model

- whose `initialize` has no `super`, or asks before it,
- whose `init_internals` asks before `super`,
- that `Rows::Row.allocate` makes, where `Row = Order` in `Rows` and another module has a class `Row`,
- that `init_with_attributes(attributes, nil)` fills again.

All other odd forms are untyped, and `presence` or `in?` of a class that has its own is the Integer that it gives.

`in?` has a type in the shop only when `prepend RoundedPrice` is taken out of `app/services/shipping_quote.rb`; without that, a control says nothing.

At commit f65197707 `bool` is also written, and the value is 7, for `previously_persisted?` of a model that defines `destroyed?` itself, or has a class below that does, and for `new_record?` of what `becomes` makes from a model with its own `new_record?`. With an `init_with` of its own a record read from YAML gives nil. A request whose `request_method` is replaced in five ways is untyped.
