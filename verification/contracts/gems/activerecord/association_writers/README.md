# Association writers

A model that says `belongs_to :user` gets a writer `user=` that takes an object of the association's class, nil, or false. For any other value it raises `ActiveRecord::AssociationTypeMismatch` before it writes anything. `new`, `create`, `create!`, `assign_attributes`, `update`, and `update!` hand a keyword `user:` to that writer.

So a method whose every run hands a parameter to such a call, as `def self.generate!(user:) = create!(user: user)` does, never comes back from a call with a value of another class. The contract gives no type to a value: the gem says the class of the parameter, which is a claim about the callers.

A polymorphic `belongs_to` takes any record, and a `has_one` may go through another association, so the contract says nothing about them.

## What it stands on

- `activerecord`: `Association.define_accessors` makes the writer, by `define_writers` in Rails 8.1 and by itself after it, `SingularAssociation#writer` calls `replace`, and `BelongsToAssociation#replace` asks `raise_on_type_mismatch!` first of every value but nil and false. `raise_on_type_mismatch!` comes back only for an object of the class of the association.
- `activerecord` and `activemodel`: the seven calls reach the writer with the value as the caller gave it. `_assign_attributes` keeps a Hash for after the other attributes, and the writer raises for it then.
- The app: no code of its own may give the model a method of one of these names. The gem asks that about each model (`AssociationWrites#given?`), and here it is taken as given.
- `association_writers_conformance.rb` hands eight values to each of the seven calls on tables of its own in memory: an object of the class, one of a class below it, nil, a record of another class, true, a key, a Hash, and a `SimpleDelegator` around an object of the class. Only the first three come back. It does not hand over `false`, which Rails 8.1 lets through and a later Rails raises something else for. The type takes `false`, so it holds in both.

## Boundary

- `assign_attributes` with one argument that is not a hash literal, `insert_all`, `update_all`, and a query (`where(user: user)`) take other values, so the gem reads none of them.
- The class that the association finds at run time is the one that the facts name for it.
- `AssociationWriters.lean` proves for every table of classes and every value that a call comes back exactly for nil, false, and an object of the class (`comes_back_only_for_the_class`), and holds what the conformance saw to that.
