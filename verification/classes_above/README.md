# Which class of a library runs a private method of the app on its own self

A library's `send(TABLE[kind], a, b)` in a `def` of a class runs on that class's objects. It reaches a private method of the app's class A where the library's class stands above A, and also where it stands **below** A, as a gem's controller below ApplicationController does.

- `above_forms.rb` runs 29 forms with Ruby and asks the reader of the libraries' calls whether it counts the call. `LOADED=1` lets the process that reads hold the classes.
- `shop_cases.rb` runs five of them in a booted app through bin/probe. `ONLY` picks one, `NAMES=1` lists them.

> A call of a library's class C counts for a private method of A where the classes above A hold C, or the classes above C hold A. Where a text gives C's name a value, or computes a superclass of C, C may be any class.

> An app's own `class Class` or `class Module` has every class as its object, so each call on a class counts for its private methods.
