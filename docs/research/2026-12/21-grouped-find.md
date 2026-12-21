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
declarations returned a complete record for one id. After, only the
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
