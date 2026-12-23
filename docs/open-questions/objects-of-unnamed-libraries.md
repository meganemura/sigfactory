# What gives `x.to_s` or `x.empty?` a type, where nothing is known of `x`?

## What is unsure

Nearly every body of `==`, `to_s`, or `empty?` gives the same type, so a method that ends with `x == y` could be `bool` with nothing known of `x`.
Some libraries answer with another value: `Vips::Image#==` gives an image, `ActiveRecord::Relation#==` may give nil, and a `Jbuilder` answers any name.
A rule was built that counts such a class only where the application's text names it or its library.
That is a premise about where values come from, and it does not hold.
In Writebook, the `.jbuilder` templates hold a `Jbuilder` that no text names, and `json.blank?` gives nil there.
`ActionText::Content#fragment` hands out nodes of Nokogiri in the same way.

## What the code does now

Eleven names count, each only where every body of it was read: `!`, `!=`, `equal?`, `is_a?`, `kind_of?`, `instance_of?`, `nil?`, `present?`, and `blank?`, which give `bool`, and `==` and `eql?`, which give `bool` or nil.
`EveryAnswer` reads the bodies of the booted application and those in the Ruby files of its gems that are not loaded, and `EveryValue` reads the application's texts.
A definition by a computed name, an OpenStruct of parsed data, and a class with none of Ruby's own methods that a method makes each take the names away, unless the text settles which names they give.
`NameDefiners` finds the methods of the gems that define a method by a name they are handed, 223 to 330 of them in the four applications below, and a text that hands one a name it does not write takes the names away too.
A call of any other name on a value with no type is untyped, and so is a method that ends with it.

One thing stays out of sight: a body that a library makes after the boot under a name that no text spells and no text of the application hands on, by a computed name, from a string, or in a compiled file.
A name that one library hands to a definer of another through an object is not followed either.
Of a library that is loaded, the process shows what such code made up to then.

## Size

At 2026-12-23, by local runs on Writebook, Campfire, CodeTriage, and Lobsters with types from bodies and interfaces on, this many methods gained a type:

| What counts | Methods |
|---|---|
| Any of 34 names, taking for granted that no object of a library that the text does not name is asked one | 91 |
| The eleven names, as the code does now | 55: Writebook 16, Campfire 16, Lobsters 14, CodeTriage 9 |

`sigfactory check` printed the same number of lines with the eleven names and without them.

## What would settle it

The bodies of `to_s`, `empty?`, and the names of strings and numbers read as those of the eleven names are, and a rule for the classes that answer them with something else.
