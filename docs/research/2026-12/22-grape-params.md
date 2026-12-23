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

The page was first the rule on paper. An attack on it found three misses, and the section [What the attack changed](#what-the-attack-changed) says what became of them. The rule below is the one the code follows, behind `Sigfactory.grape_type_inputs = true`.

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

**Nothing writes between the check and the read.** Only the literal block of a route has the types. A helper may run from a `before` filter, where the value is still text, so `params` in a helper has none.

- **W1.** In the block, in each `after_validation` filter, and in each helper method the endpoint answers, a gem's included, `params` is only the receiver of a method on a list of reads, or the argument of `declared` or of a class that copies it. Each read on the list gives a value or a new object. Any other use, such as `Service.new(params)`, `other = params`, `params.itself`, or `params.each`, takes the types of that endpoint away. A write that names its key, such as `params[:k] = 1`, takes away the type of `k` alone.
- **W2.** The same holds in the `before` and `before_validation` filters, but a write that names its key does no harm there, since the check comes after it.
- **W3.** In every other text of the app, wherever it lies, no code uses `x.params` in any other way than those reads. An entity, a subscriber, or a service that is handed the endpoint, its `request`, or its `env` would reach the params so.
- **W4.** No text hands on the name, as `delegate :params`, `send(:params)`, `send("params".to_sym)`, and `method("params")` do. A call that takes the name for a key, a param, or a column is on a list.
- **W5.** In a file that is no controller, template, or test and defines no API, a `params` with no receiver may be an endpoint's too, unless the class around it defines `params` itself. In a block that `instance_eval` runs, it may be so in every file.
- **W6.** Each method that something other than Grape puts on `Grape::Endpoint` is read as a helper, and `@params` as `params`.
- **W7.** The code of W1 does not reach the endpoint in a way that names no params. It runs no string as code, sends no computed name to the endpoint, reads no variable of it by a computed name, hands on no `binding`, and neither defines `params` nor extends the endpoint.
- **W8.** In every other text, no string of code holds `params` or is one the text does not give, no variable of another object is read by a computed name, and no `x.send(name)` is written in place. No code gives one object another `params`, with a def on it or with a module that defines one.

A write that no text shows is outside the rule: another object that sends a computed name to an endpoint and writes what it got later. So is a write in the code of a gem that is no helper of the endpoint.

**When nil goes.** The type loses its nil in three cases:

- **N1.** A default that is not nil runs after the coercion.
- **N2.** `k` is required, and `allow_blank: false` runs after the coercion.
- **N3.** `k` is a required segment of the path in every route of the endpoint, and no `before` or `before_validation` filter writes `k`. A segment is a text that is not empty, and Grape writes it over the body and the query.

## What stays untyped

- A key with no `type:`, with `coerce_with`, with several types, with a class of the app, `JSON`, and `File`.
- A key declared only inside `given`. When the condition is not met, its validators do not run, and the raw value stays.
- `Hash` and `Array`, and what is inside them: code that reads one can change it in place, as `params[:tags] << 1` does.
- The result of `declared(params)`.
- `params` in a helper, which runs for many endpoints.

## What the attack changed

- A helper called from `before` reads the text, and so do `rescue_from` and `finally` after a refusal. The first rule typed `params` in every helper. Now only the route's own block has types.
- `params.itself`, `params.tap`, `request.params`, and `env["api.endpoint"].params` all give the object itself, and a write through each shows in `params[:id]`. The list of reads now holds only reads whose result is a value or a new object, and W3 reads every `x.params`.
- `params[:tags] << 1` puts an `Integer` into an `Array[String]`. Arrays and hashes have no type now.

Writing the code showed one more: a `before` filter that keeps the object (`@kept = params`) lets the block write through it later. W2 covers it.

A second attack ran on the code and found seven forms that kept the type of a written key. A service with `delegate :params, to: :@api` was the ordinary one: the rule had looked only for the text `x.params`. W4, W5, and W6 came from it, and none of the seven has a type now.

A review after the merge ran 28 blocks as real requests, nearly all with a write, and eleven of them kept the type of a key that then held a text.
The code of the other files was found by a list of folders, so a service in `extras/` or a Rake file was not read. The block itself could run a string, build the name `params`, define `params` on the endpoint, or extend it.
W7 and W8 came from it, and W3 now reads the list of the app's texts that every other rule reads, on each run and not only when the app boots. None of the eleven keeps a type.
On doubtfire-api, all 485 types stay.

## How it was checked

`verification/grape/params_conformance.rb` defines an API, sends it 4,000 requests with a fixed seed, and holds each param to its type. On Ruby 3.4.10 it held 10,575 to 17,012 values to 32 types with none wrong, on each of Grape 2.0.0, 2.4.0, 3.0.1, 3.3.7, 4.1.0, and 4.2.3. Five endpoints that write their params in plain sight had no type.

## What it gives on a real app

[doubtfire-api](https://github.com/doubtfire-lms/doubtfire-api) is a public Rails app with 385 Grape routes, on Grape 2.3. One run each, with scarp, types from bodies off:

| | before | endpoints known | with `grape_type_inputs` |
|---|---|---|---|
| findings under `app/api` at the default level | 3,765 | 248 | 274 |
| typed calls, whole app | 19,868 of 39,880 | 23,158 | 24,104 |

Most of what went away was false: a block of a route was read with the API class as self, so `error!`, `requires`, and every helper were refused.
Of 585 declared params, 485 have a type, and 268 of those are never nil. The other 100 are files, hashes, arrays, and JSON.
Many of the findings that came with the types say that a required param can be nil, as in `params[:weeks_requested] < 1`. That is what Grape does with `weeks_requested=`, and `allow_blank: false` closes it.
The last column was measured before a test such as `if params[:page]` counted for the next read.

## What is not done

The type rests on methods of Grape that no contract lists yet, so a new version of Grape is covered only when the script above is run on it. That is one reason the switch is off by default.
