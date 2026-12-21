# Dispatch inside a default-scoped relation

A named scope lambda runs with a relation as self. Even a Rails enum
lambda dispatches where on that receiver. The source of the enum
alone does not establish the result.

## Reproduction

Use Ruby 3.4, Active Record 8.1.4.1 and an in-memory SQLite table
parcels with integer status. Load the following in a model source file
with sigfactory's enum and scope recorders installed.

```ruby
module Shadow
  def where(*) = "other"
end

class Parcel < ActiveRecord::Base
  enum :status, [:active, :closed]
  scope :available, -> { active }
  scope :recent, -> { available }
  default_scope { extending(Shadow) }
end
```

Without the default scope all three calls returned a relation. With
it all three returned String. Reflect.model added the grouped relation
reason because the default scope can extend its receiver. On c8958320,
rendering these reflected facts still declared active as a relation
on all four generated surfaces in both cases.

## Guard

Reuse the existing extended_scope? predicate used by query contracts.
When the default scope is unresolved or all may be replaced, leave
named and enum scope returns untyped on every receiver. Keep the
methods and explain the missing precision. The guarded writer
withheld four of four active returns on the changed fixture and
preserved all four on the plain fixture. Predicate methods remain
independent. The writer regression passed 55 assertions.

This conservative guard also withholds scopes for grouping alone
where a relation may in fact be returned. No coverage gain claimed.
It does not settle arbitrary runtime replacement, association-only
extensions or cached dependency evidence for another model. Verify
should consider dispatch across scoped receivers. Measure should
replay runtime and check application losses before integration.

## Association dispatch and ambient scoping

Measure reproduced the same failure with an association extension.
On Active Record 8.1.4.1 and SQLite, remove the default scope above,
define available as a scope calling where(status: :active), and add
a foreign key owner_id and the following owner.

```ruby
class Owner < ActiveRecord::Base
  has_many :parcels, -> { extending(Shadow) }
end

owner = Owner.create!
plain = Parcel.all
owner.parcels.scope.scoping do
  p [Parcel.active.class, plain.active.class, Parcel.all.active.class]
end
```

Ordinary class calls to active and available returned relations.
Calls on owner.parcels returned String. Inside the block both class
calls also returned String. The three printed classes were String,
Parcel::ActiveRecord_Relation and String. The association relation
became the current scope for class dispatch. The earlier plain
relation retained its own dispatch. Reflect recorded grouped proxy.

Apply the existing association extension check to named and enum
scopes, including the query methods recognized by ScopeBodies and
the scope runner. Withhold a possibly affected result on the class,
association relation and collection proxy. A class-only exemption
would have missed ambient scoping. Keep the ordinary relation case.
An extension that changes an unrelated query can still cost precision
because the facts do not record exact query dependencies per scope.
Unchecked mutations and arbitrary extensions applied after boot are
outside this fix. No coverage gain claimed.
