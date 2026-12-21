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
