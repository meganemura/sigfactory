# The names that a private method's parameter holds, and whose body a class body is

`Loader.public_send(operation, path)` in a private method calls by the names that the method's callers write. A type that rests on them stands as long as no other name reaches the parameter. Two questions decide it, and each script here asks Ruby first.

## Which calls may run a private method

`hidden_callers.rb` hands a name of its own to the parameter in over a hundred ways, or opens the method first, under two orders of the parameters, and compares what Ruby sent with what `GivenNames` says. `shop_cases.rb` keeps the ways that no other reader sees and replaces a typed method of a booted app through them.

What gets past a list of calls by a name: a call by a name that is handed the word for another one (`x.send(:send, "ref#{part}", ...)`, `x.public_send(:method, "ref#{part}")`, `x.try(:send, ...)`), a block made of a computed symbol, two literals beside each other, and `send(:public)` in the class body after `private`.

> A call by a name counts by the name it runs in the end. Where that is a literal which is itself a call by a name, a level (`public`), or a second name (`alias_method`), the arguments move up by one and the question is asked again, whichever call stands outside. A name that the text puts together out of parts counts wherever it stands, and not only as the first argument.

A name that the app gives to one of these calls is the call itself: `alias go_on send`, `alias_method :go_on, :method`, `alias pick instance_method` on the class.

> The reader of the callers takes the texts with Ruby's own names put back, for each name that it asks about: the calls by a name, the ones that give a method object, `to_enum`, `try`, and the levels. A list of the names put back that is shorter than the list of the names asked leaves the rest open.

## Whose body it is

`class Top` opens the class that the constant holds. `macro_owners.rb`, `listed_cases.rb`, `directive_owners.rb`, and `late_owners/run.rb` open a class, or put a module into it, under another name: a constant that a text writes, one from `const_set`, and one of its module (`AC = ActionController; class AC::Base`).

> The name of a class body, of an entry in a list of constants, or of a receiver of `class_eval` stands for the class of that name only where no text gives a value to the constant, or to one of the modules in front of it. A superclass counts as shown only under the same condition, up to `Object` or to a class that the booted app knows.
