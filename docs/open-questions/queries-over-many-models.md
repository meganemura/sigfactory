# How should a query on any of many models be typed?

## What is unsure

A loop over models gives the checker a union of all their relations.

```ruby
[Order, Customer, Coupon, Comment, LineItem, Payment].each do |model|
  model.all.where(id: 1)
end
```

A checker joins the overloads of a method over a union in every combination, Steep in `Interface::Builder#union_shape` and scarp as Steep does.
It drops a pair only where no call fits both, so n models with k overloads that may take the same arguments give up to k^n of them.
`where` has five overloads, and `select` with its key first two that fit together.

## What the code does now

A model that a text lists in one array with more than 10 of them keeps `select` untyped (`ModelLists`, `Signatures::Model#keyed_select`).
Nothing guards `where` or a union that comes about in another way. No type is wrong there: the check is slow, or it ends for lack of memory.

## Size

One file with one such loop, scarp 0.4.0, the signatures of Lobsters at 6e1ff9bae on 2026-12-23. An empty loop takes 1.8 s and 0.6 GB.

| Call | Models | Time | Memory |
|---|---|---|---|
| `where(id: 1)` | 4 | 1.9 s | 0.7 GB |
| `where(id: 1)` | 5 | 2.8 s | 1.3 GB |
| `where(id: 1)` | 6 | 12 s | 7.4 GB |
| `select(:id, :created_at)` | 10 | 2.1 s | 0.6 GB |
| `select(:id, :created_at)` | 12 | 5.4 s | 0.8 GB |
| `select(:id, :created_at)` | 16 | over 60 s | over 3 GB |

Lobsters has the last one in a migration, and `sigfactory rbs` ended there at 13 GB before the guard. No loop with `where` over 5 or more models was looked for in the target applications.

scarp joins only the overloads a call can take since 0.4.1. With 0.4.4 and every form of `sigfactory rbs` on, the same file with `where(id: 1)` over 16 models takes 1.4 s and 0.6 GB, as an empty one does.
Steep 2.2.0 takes 22 s for one model and for five, and did not end in 45 s for six. sigfactory checks with Steep where scarp has no binary, so the guard stays for it.

## What would settle it

A Steep that joins only the overloads a call can take, with the same answers as now, or no use of Steep for whole projects. Then the guard goes.
