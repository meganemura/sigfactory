# Grouped projections and find

Measure reported a registry path outside the shipped finder contract
on 55b48678. In a Shop copy with its SQLite schema on Rails 8.1.4.1,
add this association to Order beside the plain line_items collection.

```ruby
has_many :grouped_lines, -> { group(:quantity).select("count(*) as n, quantity") }, class_name: "LineItem"
```

Insert order 1 and line item 1 with quantity 2. The plain collection's
find(1) returned id 1 and its sku. The grouped proxy and its
where(quantity: 2) relation both returned LineItem with nil id and
raised ActiveModel::MissingAttributeError on sku. The ordinary record
signature promises Integer for id.

Run facts and rbs on the same fixture before and after the change.
The grouped proxy marker is present in both. Before, all four find
declarations returned a complete record for one id. In 61afe625, only the
model and its ordinary relation keep that type. The association
relation and proxy withhold all find overloads, including block and
multi-id forms. A grouped default scope reaches all four receivers.
The finder suite passed 49 assertions across six tests, with and
without the finder contract.

This is a conservative repair. The synthetic proxy is shared by all
collections for one model, so even a plain association on that model
loses its find signature if a sibling can group. A per-association
receiver distinction would be needed to restore it. The guard depends
on accurate grouping evidence. It makes no claim about arbitrary
projections or mutations after boot. No coverage gain is claimed.


## Ambient scope invalidates the plain receiver control

The first guard missed ambient scopes. On a fresh Order for each run,
wrap each of the four controls below in the following block.

```ruby
order.grouped_lines.where(quantity: 2).scoping do
  LineItem.find(1)
  LineItem.all.find(1)
  order.line_items.find(1)
  order.line_items.where(quantity: 2).find(1)
end
```

Before and after the block, each record has id 1 and a selected sku.
Inside, the first two have nil id and no sku. With scoping(all_queries:
true), all four lose both fields. A receiver distinction alone cannot
restore find safely. The revised guard withholds the registry overloads
for all four receivers when either grouping marker is present. It
retains ordinary find types on models with neither marker. Restoring
precision requires evidence that no partial projection can enter the
current scope, including from callers and callbacks.

With the revised writer, regenerating the same Shop copy changes only
line_item.rbs. The four LineItem find declarations now return untyped.
All four Order find declarations keep their record result.

## Other record finders

On the same one-row fixture, obtain a signed id before entering the
scope. Repeat the scoped query with find_by and find_by! on id 1,
find_signed with that token, first, last, take, their raising forms,
and sole. All ten returned id 1 and included sku on the class and its
relation outside the scope. All 40 combinations inside the scope
(class, relation, grouped collection and its relation) returned nil id
and omitted sku. Measure independently reproduced first and take.

Matching a finder implementation does not establish the columns
selected by its caller. Check both the contract and registry paths.
Compared with the find-only guard, 24 more complete-record promises
disappear from line_item.rbs. No other generated file changes. These
are local declaration counts, not application coverage. The default
registry omits sole. Exercise it separately with SIGFACTORY_RELATION_READS=1.

This conservative guard also costs precision for groups selecting full
rows. It does not prove the absence of partial rows from unmarked
projections, enumeration or other record-loading APIs.

## Contract evidence

A guard in the renderer alone still left take in the set of answered
members. The regression against c7d904bd failed on Order's singleton
object. Move that check into Writer#withheld for answered finder
contracts. Keep the registry check for missing contracts. Replaying
the Shop facts again moved the withheld signatures after the standing
ones in line_item.rbs. The sorted lines were identical and all other
files matched. The test inspects the writer before rendering files.

## Loaded records and projected ids

Measure reproduced two paths around the finder guard on Rails 8.1.
The block form of select reads loaded rows. A loaded collection
can answer pluck from the attributes of these rows, including nil
for a projected-away id. An unloaded query may instead return an
integer or raise. Database nullability alone cannot justify this read.

On the same grouped markers, allow nil for the id reader without
changing the writer. Withhold select and pluck across the class,
relation, proxy and association relation, including inside scoping.
This conservatively loses column select and unloaded pluck overloads.
A future split needs evidence about projection, receiver load state
and the current scope. This guard cannot establish that arbitrary SQL
projections are safe. Check id aliases and calls through Enumerable
separately. No claim of formal verification.

Reproduce with the grouped-find Shop input in Measure PR 540
(02a116d7), then run the separate grouped-finder-exits cases.
The latter exercise the call chains through the finders. The former
exercise the id reader itself even if the finder is untyped.

The focused writer suite passed 92 assertions in six tests and
Steep accepted signatures.rb. Order retains its nominal Order::Id
with nil added. The registry emits eight additional untyped methods
per affected model in this fixture, four each for select and pluck.
The alias writer names the underlying reader directly in RBS.

## The current scope reaches the subclasses of an STI table

Active Record looks up the current scope through the superclasses of a
model. A block of `scoping` on a relation of the base class is
therefore in force for each subclass too. On Rails 8.1.4.1, inside
`order.grouped_coupons.scoping`, where the association groups the base
class Coupon, `GiftCoupon.first.id` returned nil, `ids` returned
`[nil]` and `pick(:id)` returned nil. With an association that extends
the relation of Coupon, `GiftCoupon.active` returned the String of the
extension.

The marker of a grouped or extended scope is recorded on one model, so
the first guard left the subclasses typed. The guard now reads the
whole line of a model: its superclasses and its subclasses. The test
`test/withheld_finders_test.rb` holds both directions, and a model
outside the line keeps its types.

## What stays open

A query method such as `where`, called on an association whose
extension defines `where` itself, still has the type of the registry.
`test/probes/extended-scopes` keeps this case as a known hole. The
booted app can list the methods of each extension, so a later change
can withhold only the names an extension defines.
