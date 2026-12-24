# Stored writers: what a hash may hand to `attr_accessor`

A rule types what `attr_accessor` stores by the calls of its writer.
Active Record and Active Model call the same writer for each key of a hash, and no text shows that call.
`shop_cases.rb` holds 34 forms, each with a class and a word of its own.
Rails gave the value of each form in a runner.
`ONLY` names the words of the forms that stand in one shop, because a hash of unknown keys on a receiver that the checker does not know hides the other forms.

The rule ran on ee5d605c2 (`lib/sigfactory/keyed_writers.rb`).
The type was `::String | nil` and Rails gave 1 for these:

| Way | Forms |
| --- | --- |
| `super` with a hash, in the record's own `initialize` or `build` | wqae, wqaf |
| a send of `new`, a method object of `new` | wqag, wqah |
| nested records by `_attributes`, as a key or as a writer | wqai, wqaj, wqak |
| an object that walks pairs | wqao |
| `attributes=` in a multiple write | wqap |
| `with` on a plain class: keys of data, a splat of a written hash, a send | wqau, wqav, wqaw |
| `update_attribute` with a computed name of the type String | wqbg |

The other forms had no type, and the two controls had one. The send of `update_attribute` (wqbh) has a value and no judgment here.

The causes are four:

- A call counts by the type of its argument, and the test asks which types are hashes. It should ask which types are surely none.
- `super`, a send, a method object, and a multiple write are calls of the same methods without their name in front of an argument.
- A hash for one record holds the hash of another under a key that ends in `_attributes`.
- `Object#with` writes to an object of any class, so a splat there has no class to stop at.

## The head e19b696ad, with SIGFACTORY_STORED_WRITERS=1

The 34 forms of `shop_cases.rb` have no type any more, and the two controls keep theirs.
`more_shop_cases.rb` has 41 further forms, two of them right. Ten of them were typed `::String | nil` and held 1:

| Cause | Forms |
| --- | --- |
| `permit` takes names that no text spells (`params.permit(*names)`, `params.permit(Card.instance_methods(false).map(&:to_s))`), in a call, a local, or a method | wxap, wxaq, wxar, wxas, wxbi |
| a relation keeps a hash for its next `new`: `where!`, `merge(hash)`, and `with_options(hash)` | wxam, wxan, wxao |
| the receiver is a class above: `ApplicationRecord.subclasses.each { \|kind\| kind.new(data) }` | wxaf |
| a string that runs as code spells the name: `eval("new(title: 1)")` | wxat |

Ways out, in the same order:

- Take a type of parameters for keyless only while every `permit` and `expect` in the texts spells its names, as the rule does now for `permit!`.
- Count `where!`, `merge`, `merge!`, and `with_options` among the calls that fill, or ask which calls of a relation surely keep no hash.
- Let a receiver typed as a class above the writer's count as one that may be the writer's class.
- Read the words of a string that runs as code as names.
