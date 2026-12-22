# Does a finding on `present x, with: Entity` hold?

The rule under test: for each Grape entity, write an RBS interface with the names the entity surely reads from the object, and give `present` one overload per entity. The checker then refuses an object that lacks a name. No value gains a type, so the rule is wrong only where a request works and the checker refuses the call.

`cases.rb` holds 78 calls. `write.rb` sends each through a real Grape API and writes the same call, with the interface the rule gives, for the checker. `run.sh` prints both answers.

```sh
GEM_HOME=(grape, grape-entity) sh run.sh CHECKOUT DIR          # the rule as first stated
FIXED=1 GEM_HOME=(grape, grape-entity) sh run.sh CHECKOUT DIR  # with conditions 1 to 4
```

Run on 2026-12-22 with Ruby 3.4.10, Grape 3.3.7, and grape-entity 1.0.4 and 1.1.0, whose rows are the same. Steep and scarp agree on every row.

| | works, refused | fails, refused | works, passes | fails, passes |
|---|---|---|---|---|
| As first stated | 39 | 4 | 34 | 1 |
| With conditions 1 to 4 | 21 | 4 | 52 | 1 |

Of the refused rows that work, four are documents that are wrong (an Integer under `type: String`), which the rule means to report, and one is a private method, which the rule leaves out by a condition that `write.rb` does not read.

## Conditions

1. **An element of an array is all that one object may be.** The entity takes each element as it takes a single object, so an array may hold hashes, `OpenStruct` objects, and nil. The same holds under `using:`.
2. **The call names the entity in its own text.** Overloads cannot say "pass when the entity is not known": a union of two entities, a value typed `Class`, a class that is no entity, `with: nil`, and a splat match no overload and are refused. A parent's type also holds a child that unexposes the name. So a finding is kept only when the call reads `with: Constant`, the constant is an entity, and the call has no splat.
3. **A later key made by a proc may be any key.** Where two nestings have one key, the last exposure of each key stands and the others are not read. The same goes for a nesting around the name.
4. **Every method that grape-entity defines on the entity is grape-entity's own.** The app can answer `to_json`, `options`, `delegator`, or `object` itself, and each of them decides what is read. The booted app says it for all of the names at once.
5. **The object answers only what its signature says.** A `SimpleDelegator`, a class with `method_missing`, and an object with a method of its own answer more.
6. **Some format of the API reads the entity.** The txt formatter and a formatter of the app do not.
7. **A documented type refuses only the values JSON writes as another type.** JSON writes a URI, a Pathname, an IPAddr, a Range, a Regexp, a Rational, an exception, and a module as text, and an `ActiveSupport::Duration` as a number. A list of what a documented type allows misses some; the list of what it refuses is short: Integer, Float, true, false, Array, and Hash under `String`.

`body` called after `present` replaces the answer, and the name is not read either. The refused name is still wrong there.

## The built rule, in a booted app

`app_cases.rb` adds more calls: plain classes with no signature of their own, records, and other ways to write the call. `app.rb` writes them and the calls above into a Rails app that has Grape, one API a file, sends the real requests, and holds them against `sigfactory check`. The app was a copy of `test/fixture/shop` with grape 3.3.7 and grape-entity 1.1.0 in its Gemfile, `Sigfactory.grape_check_entities = true`, and `require "ostruct"` in an initializer.

```sh
ruby app.rb write APP
(cd APP && bin/rails runner app.rb run OUT && sigfactory rbs && sigfactory check --no-baseline > CHECK)
ruby app.rb report OUT CHECK
```

`GLOBAL=1` takes the two calls that change how a whole API answers; both pass. Of the other 153, 105 work and pass, 14 fail and are refused, 5 fail and pass, and 29 work and are refused. Steep and scarp agreed on the 147 that ran with both; the six named `call:` and `control: on self` ran with scarp alone. The 29:

- Seven are wrong documents, which the rule means to report.
- Three come from the reading of the call: `self.present` with an entity the text does not settle, and with a splat, keeps the checker's own words, since only a call with no receiver is looked up; and a nearer constant that is no entity is passed over for an outer entity of the same name.
- Three are columns that a query makes: `select("... AS extra")`, and a column of a join.
- Eight are objects that answer more than their class says: `method_missing`, `SimpleDelegator`, `delegate_missing_to`, `extend`, and a method of the object's own.
- Two have their answer replaced after `present`, and one is guarded by `respond_to?`.
- Five are findings about something else in the call: `OpenStruct.new(id: 1)` three times, `Order.first.id`, and a signature of a case that names a type the app does not declare.

## The rule with conditions C7 and C8

`more_cases.rb` holds 53 calls for the two conditions that came last: an object that answers any name, and a name that a query gives. The app collects the names of its queries as a whole, so these run alone, with `MORE=1`.

Of the first 153 calls, 18 that work are still refused: the wrong documents, the rare forms the rule leaves, and findings about something else in the call. Of the 53, Steep and scarp both refuse 16 that work. Four of these come from the case and not the rule (a method RBS gives to part of a union, a call on nil, a child the signature does not say, a query argument). The other 12 have three causes:

- **The type is read only at the top.** An object that answers any name, or a record with a queried column, passes as itself and in a plain list. It is refused in a list that may hold nil, and under `using:` where a method gives it and not an association.
- **`map` with a block, right in the call.** The overload types the block, so the refusal is said of the block's value, with another id, and is not read as one of `present`.
- **A queried name that no text spells:** the star of another table, a name with an interpolated part, and a list of columns kept in a constant with no `AS`.

The next version, on c9d1b64f, no longer refuses those 12 calls. `form_cases.rb` holds 94 more: ordinary ways to make, choose, or load the object, most with a control beside them that asks for a name the object lacks (`FORMS=1`). Steep and scarp agree on all of them: 51 pass, 36 fail and are found, 5 fail and pass, and 2 that work are refused. The two start a list with `[]` in the argument itself (`[1].each_with_object([]) { ... }` and `inject([]) { ... }`). The checker gives the object no type there, and the refusal says "this object". An object with no type cannot be let through as a whole, since `Order.find` with an untyped id is refused the same way and rightly; an empty literal in the argument tells the two apart.
