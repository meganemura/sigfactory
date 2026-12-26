# Interface parameters

The paper and the first trial of the rule that gives a parameter with no type an RBS interface of the methods its body needs.
The rule as built, with an example, is in [the signatures](../../docs/signatures/README.md#parameters-with-an-interface-of-what-the-body-asks).
`lib/sigfactory/needs.rb` reads the bodies, and `lib/sigfactory/interfaces.rb` asks the callers.

## What the type claims

[The goals](../../docs/goals.md#where-types-come-from) say that how a body uses a value never gives a type: `x.downcase` does not make `x` a String.
The interface does not say what a value is. It says that every run of the method which ends without an exception calls these methods on it, so a value that lacks one of them never comes back from the call.
Every member returns `untyped`, so no value gains a type from an interface.
Coverage therefore counts these parameters apart from the ones with a class.

## The rule

Let `x` be a required, optional, or keyword parameter of a method that the application defines.

1. **Sure calls.** S holds the methods that all the ways out of the body have called on `x`: the normal end, each `return`, and each `throw`. A way that ends with `raise` asks for nothing. What a `raise`, a `throw`, a `nil?`, a `!` and the like do is taken from Ruby only where no text of the app, checked or not, gives the name a method in any class, by a `def`, an `alias`, or another way; a definition whose name the text does not say counts for each of them. A macro of any library may make a method of a name it is given, as `config_accessor :raise` does, so a text that spells one of these names as a symbol or a string counts too, but for `&:name`, a send, a setting (`config.on_error = :raise`), and an option that is true or false (`raise: false`). For a name that no text spells, the methods that the booted app holds on its own classes are asked. What stays taken for granted: no macro of a library, in a file that the boot does not load, makes a method of such a name from a value that no text spells. The body is read once for a value, once for nil, and once for false.
2. **The value that was passed.** A write that may put another value in the name ends the reading. Other uses of `x`, such as storing it, take nothing from S. A block that runs one time before its call returns (`tap`, `then`, `synchronize`, `transaction`) is read as the statements around it, and a `Rollback` raised in a transaction leaves its block and not the method.
3. **Handed on.** Where `x` is an argument of a call that surely reaches methods of the application, what they all need is needed too. `Klass.new(x)` reaches `initialize` only where the class has Ruby's own `new`. In `m(x || other)`, a value that is neither nil nor false arrives as it is, so it needs what `m` needs; nil and false do not arrive, and `m` asks nothing of them. In `m(x && other)` it is the other way round. Where a def holds a value that the checker does not follow, as a list that code fills, only a call that no such value decides is read: on self, on a constant, or on what a call on one of those gives with no argument and no block. Where the doubt is about the call itself, or about a nil that a second read may give, none is read.
4. **S says something.** Methods that every object answers are left out, and with none left there is no interface. Where the body calls them beside S, the type is the interface and `Object`.
5. **All bodies that may answer.** A method above or below counts with its own needs, and a method that something may define again gets none.
6. **A class wins,** and the interfaces are written after the last round of body inference.
7. **The callers have the last word.** The code is checked without the interfaces and with them. A new line stays only where the value surely lacks a method, the body asks for it before anything else can end the run, and nothing around the call may take the exception. A line for a value that may be nil and may be an object, where the body does not take nil, lets nil through: the parameter is `S | nil` from then on, its body reads it untyped, and the callers are asked again. Such an interface no longer says that nil raises, and it still says what every other value needs. Any other new line takes the interface away. So does a line for a value of a class where the body asks for a method that some signature gives a block in every overload, as `row.transaction { ... }`: no checker lets such a method stand for one of an interface, which may be called without a block, so it refuses a value that has it too. A line in the body of the method itself says that the body calls more than S on some way, and gives the method the overload for its body (below). The code is checked twice: as sigfactory reads it, and as plain Steep reads the signatures by themselves.

The first version of the rule asked for more: that each read of `x` be a call of S, and that no caller pass a nil or an empty literal. The seventh condition took their place, since it asks the checker about the callers that exist.
A later one wrote each parameter over itself, untyped, at the head of its body, so a body could ask for more than its interface held. Only sigfactory's own check read the bodies so: plain Steep then refused 117 calls that were right in the bodies of three of the applications below, and the step went.

## A parameter that takes any value

S is empty for two kinds of parameters. For one, some way through the body asks something, and other ways do not. For the other, no way asks anything: `def greeting(name) = "Dear #{name},"`.
`lib/sigfactory/any_value.rb` tells the second kind apart, so that a reader of the untyped list knows where a type is missing.
It holds only where every read of the parameter, and of each local that may hold it, is one of these: a test, the value given back, a method that every object answers in public, the right side of a comparison whose left side is a value of Ruby's own or a record (where no text of the app defines a comparison), an array or a hash that goes nowhere else, a key that is looked for in a hash of Ruby's own that the texts show, or written there where no line gives a key back, an argument of a method of the app that takes any value there, and a call on it, or with it as an argument, for which the checker knows a class of it. The parameter is untyped to the checker, so it knows one only below a test such as `is_a?(String)`. `x || other` and `x && other` only test the left side, so such an argument is read as `x` where nothing asks anything of the other side. Every other read settles nothing: storing it, a library's method, a block or a `yield`, `case` with a computed value, a `super` that names no arguments, `binding`, and an `eval`.
The claim is about the body alone. What the caller does with a value that the method gives back is the caller's.
The RBS says so in one of two ways, and the rows in `results.json` have `any`, with what is written as `takes`. Neither is a weaker way to say `untyped`: each says that the reads were all followed. They are counted apart, and no parameter gets one because its reads could not be followed.
Where some way through the body calls a method that every object answers, the type is the interface of all such methods: `::Sigfactory::_Needs_to_s` for `greeting`. Every object but a `BasicObject` has them, and a `BasicObject` makes `greeting` raise, so `top` would say too much. This interface may hold a method that only some ways call, which an interface of needs may not, since only a `BasicObject` lacks one.
Where no way calls anything on it, the type is `top`. A body that reads it in a way a checker does not take for a `top` gets the overload for the body, with `untyped` in its place. That overload stands first then: checkers read the body's parameter as the union of the overloads, and take the first of `untyped` and `top` in it.
The callers are asked as for an interface. A checker refuses a `BasicObject`, a `void`, a `top`, and a value it knows only by an interface without those methods. Any such line takes the type away, and the row then has `any` alone.

## The class that a library raises without

The goals rule out a class from how a body uses a value, since `x.downcase` fits many classes. A check that a library makes of the class itself is another thing: `Order.create!(customer: x)` comes back only for an object of `Customer`, nil, and false, because the writer of the association asks `is_a?` and raises.
So the class of the association is among what the body needs, under the same rule: on every run that ends without an exception, on the value that was passed, with every body that may answer, and with the callers having the last word.
Five things have to hold beside it:

1. The app holds the bodies between the call and the line that raises that were read. The contract [association writers](../contracts/gems/activerecord/association_writers/README.md) names them, with a conformance that hands eight values to each of the calls and a Lean model.
2. No code of the app may stand on the way: a definition of one of those names on the model, on a class or a module above or below it, or on an owner that the text does not show.
3. Active Record's own writer answers on the model and on every model below it, each for a `belongs_to` of that same class. A model below may declare the association again with another class, and `composed_of :customer` writes `customer=` itself, so sigfactory asks the booted app who answers. A model below that only a text shows, or a `belongs_to` in code that runs after the boot, takes the class away.
4. No object of the app answers `is_a?` in another way: no text defines one, none makes an object without Ruby's own methods, and none names a class of the booted app whose objects do not have Ruby's own `is_a?`, such as `ActiveSupport::Deprecation::DeprecatedObjectProxy`. That no gem hands the app such an object by itself is taken for granted.
5. nil and false are let through, since the writer takes both.

A `belongs_to` of one class is the only such place so far.

## The type of the place

A parameter that every run only hands on takes the type of the place it goes to (`lib/sigfactory/passed_on.rb`). `HandedOn.lean` has the theorem for a value that stays as it is.
`x || other` hands on every value but nil and false, which are let through: the call then passes the other one.
A value may also hold others. `def m(names)` may hand `names` to a method that runs `names.map!(&:to_s)`, and then to `where(name: names)`, which takes `::Array[::String]`: a caller that passes `[1]` runs well, so `names: ::Array[::String]` would refuse a call that is right. A frozen string aside, a string may change in the same way.
No code gives an object another class, so the class is sure in every body. What a list, a hash, or a string holds is as the caller gave it only where nothing runs ahead of the place, in this body and in each one on the way there. Then the type of the place is written whole, and else with its parts open: `::Array[untyped]`, `::String` for `"paid"`. A range never changes.

## The values of a rest

`*list` and `**options` hold any number of values, and RBS writes the type of each: `*::String names`.
Ruby makes the list anew for each call, so it holds what the call passed until something changes it. `lib/sigfactory/rests.rb` therefore asks every read of it to be one of these, and follows no value where one is not:

- a loop that runs its block once for each value and changes nothing (`each`, `map`, `select`, and the others of `Rests::EACH`, which a test holds to Ruby's own), with a block that takes one plain parameter, or with `&:name`;
- a splat into a call, for which Ruby makes a new list;
- a question about the size.

What `each` gives back is the list, so its value may only be dropped, or go to the caller where no block or lambda of the def reads the list later. `uniq` is no such loop: Ruby skips its block for a list of one. A write of the name, a bare `super`, a `binding`, and an `eval` end it too. Where some text of the app spells `binding`, no rest of a def with a block is followed, since a block carries the frame it was made in.
A loop, a question, or `Symbol#to_proc` that the app or a library puts another body in place of counts as a read that is not followed.

With every read followed:

1. A rest that nothing reads takes any value, an unnamed `*` among them: `*top`.
2. What every way through the block of a loop asks of its parameter is asked of each value, since a run that ends has run the block for each. The block may not `break`, `return`, `throw`, `redo`, or `retry`, nor call a method that throws, ends a thread, or leaves a fiber. A def that may run its caller's block asks nothing for sure: a `break` there ends the def. Neither does a `*list` where a text of the app spells `ruby2_keywords`, since its last value may be the Hash of the keywords.
3. `f(a, *list)` hands each value to the rest of `f`, where that starts no later than the splat and no required parameter follows it. `f(**options)` may put a value under any keyword that `f` names, or in its own `**`, so only what all of these ask is asked. `f(**options, size: 1)` puts its own value in place of one under `size`, so nothing is sure there.
4. A rest takes any value only where the body gives none of them to code that goes on with it: the answer of `itself` or `dup` on each, or of a method that gives its rest back, may hold one.
5. An attribute of an element of Action View's tag builder takes any object (`tag.span(**options)`), by the contract [tag_elements](../contracts/gems/actionview/tag_elements/README.md). It holds where the checker resolves `tag` to Action View's, and where no text of the app names the builder, gives the builder a method of the element's name, or puts another body in place of what the builder runs, such as `safe_join` or `ERB::Util.unwrapped_html_escape`. A value that is the key of an attribute takes nothing from this.
6. The callers give a rest the one class that all of them pass, under the rules that the other parameters of the method have. No value there may hold a list or a hash, which the body could change under the name that a block gives it. Where no call passes a value, the rest stays `untyped`. It also does where the calls pass several classes: a body may read each value by its place (`list.first.upcase`), and a checker would refuse that on a union.

A `delegate` line has no body to read. It hands its arguments on as they came, so the method has the parameters of the one it calls, where the booted app shows which one that is: a reader of a column or an association takes none, and a method of the app has its own. A call with other arguments raises in the target. Five things keep `(*untyped, **untyped)`: a target of several classes, a class below the target's that answers with its own method, a definition elsewhere in the texts that may take the place of one of the methods on the way (a `def self.tag` in a callback's block among them), a class below the model that declares the association again with another class, and `allow_nil: true`, where a nil target gives nil whatever the arguments are.

The method that `helper_method` writes into a controller's `HelperMethods` module hands its arguments on the same way, with `send` (the contract `actionpack/helper_methods` proves it). It has the parameters of the controller's method where the app holds one def of the name for that controller and every class below it. Where a class below has its own def, where the method is Rails' own, or where a text may write the name again, it takes any arguments as before. So it does where a text may give a view another `controller`, or names `HelperMethods` or `_helpers`, which can mix the module into the views of another controller. The class of a template's view has the same parameters.

On the same four applications, with the switches of the last table on, Campfire as it is, and views and tests left as an app has them by default:

| | parameters | with a class | with an interface | `top` | untyped |
| --- | ---: | ---: | ---: | ---: | ---: |
| before | 1,429 | 118 | 486 | 40 | 785 |
| with the values of a rest | 1,422 | 121 | 490 | 45 | 766 |

Twelve rests have a type now, and 62 stay untyped, each with its reason in `results.json`. Four `delegate` lines take no arguments or one, so the places of a parameter are 7 fewer.
Of the 62, 26 belong to a `delegate` line whose target the text does not settle, or which gives nil for a nil target. About half of the others are options of a view helper that go on to a helper of Rails.
`sigfactory check` counts the same errors as before in each application: 31, 72, 59, and 9.

## The overload for the body

Steep and scarp type a parameter in the body as the union of what the method's overloads take, and a call by the first overload its arguments fit.
So `(X x) -> T | (untyped x) { (?) -> bot } -> T` leaves the body as it was before X, and holds every call to X that has no block, or one that returns.
The checker reports nothing where a call passes a value without the methods of X beside a block that never returns, such as `{ raise }`, or beside one whose value is untyped, such as `{ |each| each.name }` or an untyped `&block`. That is a report less, and never one that is false.
No type keeps such a block out, and an overload with a parameter that no call passes makes the checker refuse the def itself.
Where the method takes no block, a call that means something passes none, and is held. Where it takes one (`&block`, `yield`, `block_given?`, or a `super` that hands it on), the parameter keeps its interface and is counted as untyped.
The body of a method with this overload gets the same lines at its own `yield` and `block.call` as with one signature.
A call that was refused for another reason, such as one argument too many, is refused in other words, since the checker names no argument when several overloads were tried. sigfactory cannot tell that from a new report, so it takes the interfaces of the methods of that name away.

## A flag

Let `d` be another parameter of the method whose name holds nothing else anywhere in the def.
S is read again twice, with `d` true in each test of it and with `d` false: S(true) and S(false).
Both hold S, and each is a claim of the same kind as S about the runs where `d` is so.
The method gets the overloads `(S(false) x, false | nil d)`, `(S(true) x, true d)` and `(S(true) and S(false) x, untyped d)`, without those that say no more than the last one.
The last one asks for more than some of its calls need, since a type cannot leave `true` out of `bool`. So it is no claim about those calls, and the seventh condition decides: a call that it refuses has to raise surely, with the flag written as a literal or left to a literal default, or the flag is left out and S stays.
Where S(false) is empty, the reads that run with `d` false are asked as in "A parameter that takes any value". Where all of them were followed, the first overload says what is written there, and the parameter counts with the interfaces. Else it says `untyped`, and the parameter is counted as untyped, though a call with a true flag is held. The same goes for S(true).

## What a trial gave

Before anything was built, the signatures were written by hand from the first version, laid over what `sigfactory rbs` wrote at 8143d7dd with types from bodies on:

| application | parameters | with an interface | one loaded class has all of S |
| --- | ---: | ---: | ---: |
| Writebook | 265 | 30 | 4 |
| Campfire | 484 | 77 | 13 |
| Lobsters | 484 | 48 | 7 |
| CodeTriage | 196 | 22 | 6 |

`sigfactory check` printed four more lines in all. One was false: `app/models/comment.rb:242` of Lobsters passes a `score` that `self.score ||= 1` set two lines above, and the checker still gives it a nil. The seventh condition is there for such a line.
tydy, asked to rename `Book#press`, stopped at both calls through the interface, since a `Book` may stand behind it. An interface alone therefore frees no name.

## What the rule gives as built

With types from bodies on, on the same four applications, but with Campfire changed in one line. As it is, `controller.prepend ActiveStorageProcessedRepresentations` in `config/initializers/active_storage_processed_representations.rb` names a class that the text does not show, so every method of the app may have another one ahead, and **no parameter of the untouched Campfire gets an interface**. The row below is a copy where `nil` stands in place of that line, to see what the rule gives once such a line is read more finely:

| application | parameters | one signature only | with overloads | of these counted |
| --- | ---: | ---: | ---: | ---: |
| Writebook | 259 | 50 | 64 | 62 |
| Campfire, one line changed | 436 | 108 | 140 | 137 |
| Campfire as it is | 436 | 0 | not measured | not measured |
| Lobsters | 426 | 106 | 171 | 169 |
| CodeTriage | 181 | 36 | 47 | 43 |
| all, with Campfire as it is | 1,302 | 192 | | |

`sigfactory check` printed the same lines with the switch on and off in each, and plain scarp named an interface in none. At Steep's lowest severity the checkers print `Unknown key ... is given to a record type` for a keyword passed to any method with the parameters `(?)`, which the methods of the interfaces have too. Steep leaves that severity out by default.
Of the parameters that stay open, 863 have no method that is called on them on every way through the body.

Two later changes, on the three applications that were not altered: an interface stays beside a caller that may pass nil and takes nil too, and the parameters that take any value are counted.

| application | parameters | with an interface | of these counted | takes any value | the rest |
| --- | ---: | ---: | ---: | ---: | ---: |
| Writebook | 259 | 64 | 62 | 37 | 158 |
| Lobsters | 426 | 175 | 173 | 48 | 203 |
| CodeTriage | 181 | 47 | 43 | 18 | 116 |
| all | 866 | 286 | 278 | 103 | 477 |

`sigfactory check` printed the same lines with the switch on and off in each: 40, 176, and 73.

With the class that a `belongs_to` takes, 11 parameters have a class: 6 on Writebook and 5 on Lobsters. Nine of them had nothing before, and two had an interface. The check prints the same lines as without it.

| application | parameters | with a class | with an interface | takes any value | the rest |
| --- | ---: | ---: | ---: | ---: | ---: |
| Writebook | 259 | 6 | 64 | 37 | 152 |
| Lobsters | 426 | 5 | 173 | 48 | 200 |
| CodeTriage | 181 | 0 | 47 | 18 | 116 |
| all | 866 | 11 | 284 | 103 | 468 |

Of those with none of these, 51 more have the type of the place that they are handed on to, as `Oauth::AccessToken.generate!(scope:)` has the `::String` of `create!(scope:)`. None of them had anything before, and one of them, in a method that takes a block, is not counted with the typed ones. The check prints the same lines with the switches on and off in each.

| application | parameters | with a class | of the place | with an interface | takes any value | the rest |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Writebook | 259 | 6 | 14 | 64 | 37 | 138 |
| Lobsters | 426 | 5 | 28 | 173 | 48 | 172 |
| CodeTriage | 181 | 0 | 9 | 47 | 18 | 107 |
| all | 866 | 11 | 51 | 284 | 103 | 417 |

A caller that passes a value of which no part is of that type is refused, as it is where it writes the value at the place, and the type stays. No caller of the three applications does. Any other caller whose value the checker refuses takes the type away, which it did for 4 parameters: `GithubFetcher::CommitSha#initialize` of CodeTriage (2), `Leaf::Searchable#unique_matching_terms` of Writebook, and `InboxMailbox#forcibly_convert_to_utf8` of Lobsters.

The parameters of public methods get the types of their callers too, and the tests, scripts, and settings are read for their calls. These are the four applications, none of them altered:

| application | parameters | with a class | with an interface | takes any value | the rest |
| --- | ---: | ---: | ---: | ---: | ---: |
| Writebook | 380 | 63 | 64 | 37 | 216 |
| Campfire | 782 | 151 | 129 | 22 | 480 |
| CodeTriage | 220 | 27 | 50 | 10 | 133 |
| Lobsters | 545 | 42 | 195 | 44 | 264 |
| all | 1,927 | 283 | 438 | 113 | 1,093 |

The methods of a `delegate` line count here too, 12 more parameters on Writebook than in an earlier count.
`sigfactory check` prints the lines that it prints with no switch, and four more: `app/models/github_url_from_base_path_line.rb:13` of CodeTriage, `app/helpers/rooms_helper.rb:56` of Campfire, and `app/models/domain.rb:102` and `app/models/origin.rb:77` of Lobsters. Each is a value that may be nil there.
About half of the parameters that stay open get a value that is untyped itself: a request's `params[:name]`, an instance variable of a controller, or a method with no type.

## One loaded class

The last column counts the parameters for which one class that the booted application holds, with its subclasses, has every method of S.
In the test suites of Writebook and Campfire, 9 of those 17 parameters were reached, and each value was of that class.
This is still a class from how a body uses a value, which the goals rule out. It is a name to suggest to a person, never a type to write.
