# Which computed names take a library's type away

One line of Writebook, `instance_variable_set "@#{instance_name}", @leaf.leafable` in a controller concern, counted as a write of nine variables that library readers give: a controller's `@_request` and `@_response`, a response's `@headers`, a record's `@errors`, a mailer's `@_message`, `@application` and `@config` of Railties, and two more. `request`, `response`, `flash`, `session`, `errors`, and `Rails.application` had no type in the whole app.
The name comes from the controller's class, so it is `@page` or `@section`, and no reading of the text shows that in general.
The types rest on [the premise on values a library holds](22-library-values-premise.md): no code replaces one in a way that hides the name of what it writes.
So such a line can count for the names it shows, and for no other.

## The rule

A write or a definition under a name that the text computes counts for a library's variable or method where the same text spells that name:

- as a symbol or a string, with the `@` or without: `%i[request].each { |name| set("@#{name}") }`,
- or by an interpolation whose written part fits it and says more than the `@`: `"@_req#{rest}"`.

A symbol or a string that is the whole name of a variable, `"@_request"`, counts in any file, whoever takes it, but for a read such as `instance_variable_get`.
Only such a symbol, string, or interpolation spells a name.
These do not, and the premise covers them: a name in parts joined by `+`, `<<`, or `join`; a `def`, a parameter, or a constant of the name that the text lists, as `instance_methods.each` does; and a name that another file hands on, as `Stub.stub(response, :headers, value)` does where `stub` calls `define_singleton_method(name)`.

A call that is handed a module or a block that the text does not show, such as `prepend(mod)`, is no computed name and counts as before.
So does a method of a computed name that a writer's may be: `Rails.public_send("#{name}=", other)`.

Some statements in a file that spells the name are not read as definitions of a computed name, before this rule as after it: `instance_eval("def #{name} = 7")`, `singleton_class.attr_reader(name)`, `undef_method(name)`, and a `define_method` in a `Module.new` that is mixed in later.

The rule holds for the four places that ask it for a library's type: `instance_variable_set` and its method objects, a string that is run, a `define_singleton_method` or another definer, and a `send` in a method that may be `extend`.
The rules on the app's own classes read none of this, since no premise covers them.
Nor does a type of a library's method that is not listed under the premise, such as `present?` of a number: a name that the text computes and does not spell still takes it away.

## Measured

Calls whose result has a type, with inference on, on the main branch of 2026-12-23 and with this rule:

| App | Before | After |
| --- | --- | --- |
| Writebook | 2,345 | 2,395 |
| Lobsters | 6,747 | 6,747 |
| Campfire | 3,253 | 3,253 |
| CodeTriage | 1,388 | 1,388 |

The calls gained in Writebook are on a request, the app's `Rails.application` and its configuration, a response and its headers, a record's errors, and the flash.
Four method results of Writebook gained a type (168 to 172), and the checker reports nothing new in any of the four.

In Campfire, `relation.public_send(direction, size)` no longer counts as a call of `extend`.
The types of `redirect_to`, `head`, and `deliver_now` still go there, for `it.prepend RoomStreamsAreAuthorized` in a block, whose receiver the text does not name.
