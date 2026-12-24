# What Jbuilder hands a block

Attacks the contract that types the block of a key, `set!`, `array!`, and a call of the builder. `run.rb` puts each form into a copy of a shop of its own, whose Gemfile has jbuilder 2.15.1, and prints the class of what the block got beside the type of the private parameter it is handed to, with the check's lines. In a template the line about `zbad` names the type. `names.rb` asks the reader of keys alone.

First head 2e6dd2317, then 4f6c2e757, then c9807e633.

## Wrong at 2e6dd2317, right at c9807e633

- `json.lines(names.each_with_index) { |name, at| }`: the builder's map takes one parameter, so the block gets the first value alone: `at` is nil, typed `::Integer`. With one parameter, a right call on the name was refused as one on a pair. The same for `with_index`, `each_with_object`, and `{ a: 1 }.select`.
- A subclass of Jbuilder with a `method_missing` or a `_blank?` of its own.
- `render partial: "line", locals: { json: Other.new }`, and `render "line", json:` after a write of `json`.
- `Array.prepend` of a module with a `map`.

## Wrong at c9807e633 (`closed_ways_forms.rb`)

1. **`method_missing` on JbuilderTemplate.** The app opens the class, prepends a module, calls `define_method`, or calls `alias_method`, in an initializer: the block gets an Integer, typed `::String`. `JbuilderTemplate#method_missing` is another name of its `set!`, and the contract asks the booted app about `Jbuilder#method_missing` alone. `_blank?`, which decides between the builder and the list, is not asked either. Way out: ask about both, on both classes.
2. **Another `json` by a way the reader does not list**, each in a partial: `locals: defaults.merge(json: other)`, `all[:json] = other`, `object: other, as: :json`, a helper `def line(json) = render("line", json: json)` that is given another, and a block parameter named `json`. Way out: count `json` as a keyword of any call but a `render` with no template name, as an index written, as the value of `as:`, and as a parameter's name where the block or the def hands it to a render, unless the block is one of a builder.

## Held

A def of a key on either class, by a module, `define_method` with a written or a computed name, or on one builder; `set!`, `_map_collection`, and `_scope` replaced; `call` and `_merge_block` in a subclass; a clone of the class; `method_missing` or a key in the singleton class; a Hash, a Set, a Range, a Struct, a directory, `each_slice`, `zip`, `group_by`, `find_each`, a relation, a grouped relation, `pluck`; `&method(:note)`, `_1`, `it`; the builder handed on by a block. About 40 lines of common template code bring no line of the check, and no key name breaks the RBS.

A Lazy raises in Jbuilder. A block parameter with a default (`|name, at = 3|`) is typed nil for any method, with no Jbuilder too (`forms_without_jbuilder.rb`).
