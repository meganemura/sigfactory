# Which attribute a hash may write

A setter such as `size=` has callers no text names: `new`, `update` and the like, handed a hash. The rule under test reads the hash's keys from the text, and gives the setter's variable a type where no hash holds its name.

- `ruby why.rb CHECKOUT` asks the rule alone, with nothing booted: 60 texts in which a hash may hold `size`. `-` is a text the rule lets through.
- `forms.rb` holds a form of the shop a name, and `p_cases.rb` gives one to `bin/probe`: `FORMS=<this folder> ONLY=<name> bundle exec bin/probe --checker scarp <a folder with p_cases.rb>`. One form a shop.
- In a booted copy of the shop, `bin/rails runner real.rb` prints what the reader gives when each form runs.

The keys are not what the text shows in these, and the reader gives an Integer or another object where the type was `::String | nil`:

- `permit("size(1i)")`: Active Record puts the parts together under `size`.
- a call named `new`, `create_x` or `where` that is trusted by its name, though a method of the app stands there and adds a key to the hash.
- a bare `to_h` or `attributes` that a library answers in this class, while another class of the app defines the name with a literal hash.
- `desk.settings` on any object, where a factory elsewhere has a transient of that name.
- `exec_query("pragma table_info(..)")`: the columns are not read from the text's select list.
- `accepts_nested_attributes_for` by `send`, or called on a class from another class.
- a constant whose `new` is delegated to the class.

Untyped, as it must be: a class above built by its `type`, a relation of it, and a `new` through `method_missing`.
