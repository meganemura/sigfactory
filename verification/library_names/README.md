# Names that a library builds

A private method gets the type of its parameter from the calls that the app's texts show, unless a text writes the method's name. A library can call it with neither: it joins a name from a part that the app writes and a part of its own, and `send` runs a private method.

| The app writes | Rails runs | With |
| --- | --- | --- |
| `attribute_method_prefix "held_"` | `held_attribute` | the attribute's name |
| `attribute_method_suffix "_label"` | `attribute_label` | the attribute's name |
| `has_secure_token :carrier` | `carrier=` | the token |
| `new("expires_on(1i)" => "2026", ...)`, as a date select sends | `expires_on=` | a Hash of the parts |
| `define_callbacks :paint, scope: [:kind, :name]` and `set_callback :paint, :after, object` | `object.after_paint` | the object that runs the callbacks |

`shop_cases.rb` has one form of each and a control.

The type is right only when no call of a library, with the count of arguments that the method takes, can join the name. A call of a library that writes a part of the name (`send("#{name}=", values)`) can run every private method whose name has that part. One that writes no part of it (a prefix and a suffix that the app hands over, the kind and the name of a callback) can run a method whose name the app's texts hold in pieces.

`given_names_shop_cases.rb` has the other direction: a send by a parameter's name, where every caller in the texts writes a symbol, and a call that Ruby or a library makes by itself (`new`, `Model.new(relay: name)`, `print`, `grep`, a Hash's default, `perform_now`, a validator) hands over another one. The parameter of the private method that the send reaches has to stay untyped in each.
