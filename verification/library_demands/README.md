# What a library's method takes, as the type of a parameter

A reading of the rule on paper in `verification/interface_library/`: a parameter that the body hands to a library's method gets the type that the method's signature gives that place, as a demand.

```ruby
def self.generate!(user:, scope:) = create!(user: user, scope: scope)
```

Nothing here is a rule of sigfactory. The scripts say where such a type is right.

## The question that decides it

A demand is right when **every run that ends without an exception held a `T`**. Then it does not matter who called, and a caller that cannot give a `T` is surely wrong.
That holds only where the library raises for every value that is no `T`. The signature does not say so: it says what is meant to be given, and a library often takes more.

`values.rb` hands 29 values to 25 places in the booted shop and lists the ones that run although the signature refuses them.

| Place | Values that are no `T` and run |
| --- | --- |
| A record's association in `create!`, `new`, `update!` | `false` only |
| A list of records in `new` | none |
| `IO.write(x, "")`, `Digest::SHA256.hexdigest(x)`, `IPAddr.new(x)` | none |
| `OpenSSL::HMAC.hexdigest("SHA256", x, "a")` | an object with `to_str` |
| `File.join(x, "b")` | an array |
| `IPAddr.new(x, Socket::AF_INET)` | nil and numbers |
| A column in `create!`, `new`, `update!` | 9 to 28 of about 28: `"3"` for a number, `:a` or `5` for a string, a text or a Time for a date |
| Any place in `where` and `find_by`, an association's too | 16 to 25 of about 25 |
| `first_or_create!(customer: x)` where the record exists | every one |

So a column's place and a query's place state no fact about a run. Of the findings of this form that a reviewer graded in the four applications ("`Label.name` takes String, not Symbol"), 10 are "unsure", 2 are false, and none is real.

## Conditions to add

1. **The place refuses.** It is on a reviewed list, each entry with the line of the library that raises, and with a run of `values.rb`'s kind that found nothing else to pass. Today that is an association in `new`, `create`, `create!`, `build`, `update`, and `update!`, and the texts and paths above. A column, a query, `first_or_create`, and `find_or_create_by` are not.
2. **`false` for a record.** Active Record tests `if record`, so `customer: (signed_in && customer)` runs. The signature of the place says `false` too, or a caller with a `false` takes the type away.
3. **Every method on the way is the library's**, not only the one that is called. `create!(customer: x)` reaches `initialize`, `assign_attributes`, and `customer=`. `own_writers.rb` has six models that write one of these (or `create!`) and take an id.
4. **The call returned**, not "the parameter is an argument of a call". `bodies.rb` has eleven bodies that hand the value over on every run and end well: a `rescue` or an `ensure` with a `return` around it, a later key of the same name or a `**rest` after it, `defined?`, a lazy relation, a job. The reading that finds the methods a body surely calls answers the same question, so both use one.

With these four, a caller that the checker does not see needs no condition: it cannot have given anything else and gone on.

## An overload chosen by the argument

`overloads.rb` writes random overload sets and has Steep check each call twice, with the argument untyped and with the type `T`.
Where every overload gives the place the same `T`, 900 calls in three seeds have the same findings and the same type of the result. The choice then rests on the other arguments alone.
With places of different types, 214 lines of 300 calls differ.

## Found on the way

`own_writers.rb` calls `create!(customer: 1)` directly on seven models. Six of them run, and `sigfactory check` refuses five of the six: "WayWriter.customer takes Customer, not Integer." The signature of `create!` follows the association and not the writer that the model defines.

## Run

```sh
cd <booted copy of the shop>
bin/rails runner <checkout>/verification/library_demands/values.rb
bin/rails runner <checkout>/verification/library_demands/bodies.rb

SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby verification/library_demands/own_writers.rb APP
bundle exec ruby verification/library_demands/overloads.rb DIR 1
bundle exec ruby verification/library_demands/overloads.rb DIR 9 mixed
```
