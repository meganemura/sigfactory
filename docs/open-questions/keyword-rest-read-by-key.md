# May a keyword rest have the type of what the body does with one of its keys?

## What is unsure

```ruby
def button(label, **attributes)
  data = attributes.delete(:data) || {}
  tag.button(label, data: data.merge(kind: "button"), **attributes)
end
```

A call that passes `data: 1` raises, and one that passes `title: 1` runs.
RBS writes one type for the values under every key of `**attributes`, so a type that refuses the first call refuses the second too.
The interface of `merge` could go to a keyword `data` that the def does not declare, as `(::String label, ?data: _Needs_merge, **untyped attributes)`.
The goals do not say whether a signature may name a keyword that the def takes only through its rest.

## What the code does now

The rest stays `untyped`: a read by key is none of the reads that `Rests` follows, and results.json names the line.

## Size

5 of the 74 rests of the four target applications, with inference, interfaces, and handed-on types on (December 23, 2026): 2 in Writebook and 3 in Campfire. Four of them take `:data` out, and one reads `:created_at`.

## What would settle it

- A decision that a signature may name such a keyword. `Method#parameters` does not list it, so a tool that compares the signature with the def would see a difference.
- Or a count of the callers on the target applications that pass such a key with a value that raises. Where it is 0, the type refuses nothing today.
