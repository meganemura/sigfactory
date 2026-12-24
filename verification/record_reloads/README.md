# `reload` gives the record itself

Attacks the contract `record_reloads` (`(?untyped) -> self`) and `writers_by:` at 8776f2e52. 62 forms, each in a shop copy of its own:

    FORMS=$PWD/forms.rb APP=<shop copy with its tables loaded> CHECKOUT=<sigfactory> bundle exec ruby ../gem_bodies/shop_run.rb

## Wrong

One cause, six spellings. Two of the five defs give what `super.tap` gives, and a model may have a `tap` that Rails made: `has_one :tap`, `has_many :tap`, `store_accessor :preferences, :tap`, `store :preferences, accessors: [:tap]`, a column named `tap`, and by its type `composed_of :tap`, which raised in the run. `Customer.first!.reload` is then nil or a relation, and the type says `::Customer`. `kept_names: ["tap"]` asks the texts for a definition of the name, and these macros and the table are none to it. A `tap` from def, `alias_method`, `alias_attribute`, `attribute`, `delegate`, `attr_accessor`, `class_attribute`, and `mattr_accessor` takes the type away.

Way out: where a contract keeps a name on a record, ask what the booted app says of each model too: its columns, associations, stored accessors, and the methods Rails generated.

## Held

- Another `reload`: from a def, an alias, a macro, a string that is evaluated, a concern, an anonymous module, a module put on Active Record or between two of the five, a prepend in `to_prepare`, one object's singleton class, and a subclass made at run time.
- `reload` of an association, a relation, and a delegator does not get the record's type.
- `writers_by:`: `new_record?` and `changes` are untyped in each of the eight forms where a `reload` writes their variable, by name or by `instance_variable_set`, on the model, in a concern, or in Active Record's own module. A `reload` with no `super` that writes nothing leaves `new_record?` a bool, and it is one.

Not tested, since the run raised: `Object#tap` replaced in an initializer (three forms; the shop does not boot with it), `has_one_attached :tap`, `has_one :reload`, `alias_attribute :reload`, `attribute :reload`.
