# What a macro of Rails makes, and what answers the name ahead of it

`macros.rb` is one shop with 26 records. Each mixes in a concern whose method has the name that a macro of the record makes (`scope`, `enum`, `has_secure_password`, `attr_accessor`, `delegate`, ...). `forms.rb` replaces one step at a time of the password finders, of later deliveries, and of merges of relations. Both are for `verification/constant_elements/shop_groups.rb`.

At fda096c2e these are wrong:

- `class_methods { def draft = 7 }` in the concern and `enum :state, { draft: "a" }`, `scope :draft`, or `has_secure_password` (which makes `find_by_password_reset_token`) in the record. Ruby runs the macro's method, which stands on the class itself, ahead of the concern's; the type is that of the concern's, `::Integer`. Four of the 26: `za`, `zb`, `zk`, `zl`.
- `ActiveRecord::Relation.class_eval { def find_by_token_for(*) = 7 }` in an initializer. The finder of the record still has the type `::Clerk | nil`, while a def of Relation itself stands ahead of the module the contract reads.

The other 22 of `macros.rb` are untyped or right. Of `forms.rb`, the first 15 shops ran, and nothing else in them is wrong.
