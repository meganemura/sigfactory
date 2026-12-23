# What gives `x.present?` a type, where nothing is known of `x`?

## What is unsure

Nearly every body of `present?`, `nil?`, `==`, or `to_s` gives the same type, so a method that ends with `x.present?` could be `bool` with nothing known of `x`.
Some libraries answer with another value: `Vips::Image#==` gives an image, and a `Jbuilder` answers any name.
A rule was built that counts such a class only where the application's text names it or its library.
That is a premise about where values come from, and it does not hold.
In Writebook, the `.jbuilder` templates hold a `Jbuilder` that no text names, and `json.blank?` gives nil there.
`ActionText::Content#fragment` hands out nodes of Nokogiri in the same way.

## What the code does now

Such a call is untyped, and so is a method that ends with it.

## Size

At 2026-12-23, by local runs on Writebook, Campfire, CodeTriage, and Lobsters with types from bodies and interfaces on, this many methods gained a type:

| What is taken for granted | Methods |
|---|---|
| No object of a library that the text does not name is asked one of 34 names | 91 |
| No object of a few named classes (`Jbuilder`, `Builder::XmlBase`, `Vips::Image`, `Parslet::Atoms::DSL`) is asked one of the 14 names that every object answers | 46 |
| The same without `==` and `eql?` | 29 |
| Nothing, over the classes that the booted application holds | 0 |

The second and the third row are ceilings, since not every other body was read.
With nothing taken for granted, four methods of Campfire gain a type once a few bodies that give the same type are read.

## What would settle it

A condition that a machine checks in each application in place of the premise: naming a library counts as naming each gem it depends on in the lock, Rails and its own dependencies always count, and an object that answers every name counts where a template or a text can hold one.
