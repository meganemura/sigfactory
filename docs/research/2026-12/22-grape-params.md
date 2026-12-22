# What can `params[:key]` hold in a Grape endpoint?

A Grape endpoint declares its input:

```ruby
params do
  requires :id, type: Integer
  optional :page, type: Integer, default: 1
  optional :note, type: String
end
get ":id" do
  params[:id]    # Integer
  params[:page]  # Integer
  params[:note]  # String?
end
```

The type of a Rails route's key was [withdrawn](22-route-keys-withdrawn.md), because a request is an object that any code may write.
Grape differs in one point: it converts and checks the value itself, after the `before` and `before_validation` filters, just before the endpoint's block.
What was written earlier is converted too, or the request ends with an error.
So only the code that runs between that check and the read can make the type untrue, and that code is short.

This page is the rule before the code. Nothing in the gem gives these types yet.

## What the conversion gives

Measured on Grape 2.0.0, 2.4.0, 3.0.1, 3.3.7, 4.1.0, and 4.2.3 with dry-types 1.9.2 and Ruby 3.4.10: each coercer was called with about 60 values, among them JSON values, subclasses of `String` and `Hash`, and objects that convert themselves.

| `type:` | what comes out |
|---|---|
| `Integer`, `Float`, `BigDecimal`, `Numeric`, `Symbol`, `Date`, `DateTime`, `Time` | the class or a subclass, or nil |
| `Boolean` | true, false, or nil |
| `String` | a `String`, or nil |
| `Hash` | a `Hash`, or nil |
| `Array` | an `Array` of anything, or nil |
| `Array[Integer]`, `Array[Boolean]` | an `Array` that **can hold nil** (`[""]` gives `[nil]`), or nil |
| `Array[String]` | an `Array` of `String`, or nil |

Two facts that a reader of the declaration would not expect:

- **`requires` does not refuse nil.** It asks for the key alone. `{"id": null}` passes, and so does `id=`, since an empty text becomes nil for every type but `String`.
- **A default is not converted.** `DefaultValidator` runs after `CoerceValidator`, so `type: Integer, default: -> { "5" }` gives a `String`.

## The rule

The booted app holds every endpoint with its validators in the order they run, its helpers, and its filters. So the declaration is read there and never from the text: `use`, `with`, `given`, `route_param`, shared params, namespaces, and mounts are then already resolved.

A block of the app's text is an endpoint's block when a booted endpoint gives its file and line as its source. One block can belong to several endpoints, as when an API is mounted twice. A type stands only when it stands for each of them.

`params[:k]`, with a literal key, reads as `T` or nil when all of these hold.

**The check decides the value.**

- **D1.** A `CoerceValidator` for `k` sits in a root scope: no parent and no `given`. Its type is in the table and it has no `coerce_with`.
- **D2.** Every other coercion of `k` at the top level, one inside `given` included, has the same type.
- **D3.** Every validator of the endpoint is an instance of one of Grape's own classes. A validator of the app is handed the params and may write any key. So may a `contract`, and a default that takes an argument.
- **D4.** A default for `k` is a value of `T` or nil. A default that is a block of no argument leaves `k` untyped.
- **D5.** The params object is the default one, `HashWithIndifferentAccess`, and no helper defines `params` or `request`.

**Nothing writes between the check and the read.** The code that runs there with the endpoint as self is the block, the `after_validation` filters, and the helpers.

- **W1.** In the block, in each `after_validation` filter, and in each helper method the endpoint answers, `params` is used only in these ways: as the receiver of a method on a list of reads (`[]`, `fetch`, `dig`, `key?`, `slice`, `except`, `values_at`, and the like), as the argument of `declared`, and as the argument of `ActionController::Parameters.new`, which copies it. Any other use, such as `Service.new(params)`, `p = params`, or `params[:k] = 1`, takes the types of that endpoint away.
- **W2.** In the same code, `self`, `env`, and `request` do not leave: each is only the receiver of a method on a list of reads.
- **W3.** `before` and `before_validation` filters may write `params`, but they may not hand it on or keep it, since what they keep can be written later.
- **W4.** Elsewhere in the app, no code writes through a reader: `x.params[:k] = 1`, `x.params.merge!(...)`, or a hand-over of `x.params`. An entity and a subscriber can be handed the endpoint or its `env`, and this is how they would reach the params.
- **W5.** No code subscribes to the events Grape sends between the check and the read (`endpoint_run_validators.grape`, `endpoint_run_filters.grape`, `endpoint_render.grape`), as the booted app answers.

A library's value that is replaced under a hidden name, such as `send(name)` with a computed name, is outside the rule, as for the other values a library holds.

**When nil goes.** The type loses its nil in three cases:

- **N1.** A default that is not nil runs after the coercion.
- **N2.** `k` is required, and `allow_blank: false` runs after the coercion.
- **N3.** `k` is a required segment of the path in every route of the endpoint, and no `before` or `before_validation` filter, and no helper, writes `params`. A segment is a text that is not empty, and Grape writes it over the body and the query.

## What stays untyped

- A key with no `type:`, with `coerce_with`, with several types, with a class of the app, `JSON`, and `File`.
- A key declared only inside `given`. When the condition is not met, its validators do not run, and the raw value stays.
- What is inside a nested `Hash` or `Array`. The outer value is typed, and its elements are not, since a callee that is handed the value may write into it.
- The result of `declared(params)`.
- `params` in a helper, which runs for many endpoints.

## What to attack

- A form in plain sight that writes the params between the check and the read and that W1 to W5 miss.
- A way for a request to reach the block with a validator of D1 not run.
- A value that a coercer gives and the table does not list.
- A path segment that is empty (N3).
