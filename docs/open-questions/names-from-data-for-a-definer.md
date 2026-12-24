# May a name that comes from data be taken for no method that defines others?

## What is unsure

`order.public_send(verb, path)` runs whatever method `verb` names.
Where it names `define_method`, `alias_method`, or `class_eval`, the call can replace any method of the app:

```ruby
Order.public_send("alias_method", "total", "count")
```

An app that lets data from outside choose such a name has a hole in its security, and no app is known to mean it.
But `docs/goals.md` asks for types that hold for every value, and nothing in the text of the app says that `verb` holds only `get` or `post`.

## What the code does now

One such call, with arguments, takes the types of the whole app away, unless the text shows every name that reaches it (`GivenNames`), or the method object is only asked (`AskedMethods`).

## Size

16 well-known Rails applications were read, by their text alone.
14 of them hold at least one such call.
The usual ones name a mail (`devise_mailer.send(notification, self, *args)`, 5 apps), a verb of HTTP in a test (`public_send(verb, action, params:)`, 4 apps) or in a client (`Client.send(method, url, data)`, 3 apps), or a helper.
In none of these lines can the reader see the name of a method that defines others.

Narrower rules were tried, and each one frees few apps, since most of them hold several forms.
The mail of Devise alone frees one of the five.
A rule that asks whether the arguments fit a definer fails too: `def_delegators(self, :total)` and `store_accessor(self, :total)` take any object first and define the names behind it.

## What would settle it

A sentence in `docs/goals.md` that says whether a name which no text of the app spells may be taken for one of Ruby's or a gem's definers.
With such a premise, a name would still count where a text of the app spells a definer's name as a value (`by: :define_method`), and `sigfactory assumed` would print the premise.
