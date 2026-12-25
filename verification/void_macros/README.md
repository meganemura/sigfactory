# A class method of a concern that a class body calls

A rule writes `void` for a method whose value no call reads. At f7121f063 it also takes a class method of a concern, called by the body of a class that includes the concern. The forms call it so once and read the value in another place.

`forms.rb` holds 26 forms and `more_forms.rb` 20, all in one copy of a shop: `CHECKOUT=<sigfactory> APP=<a shop> bundle exec ruby forms.rb`. It prints the type written for the method of each form. A def that gives a class known without the rule is no test of it, so each gives what `JSON.parse` gives.

At f7121f063 the method of the control is `void`, and 11 more:

- the value of the class: `LIST = class Page < Base; include Open; list_open; end`. Main (fda096c2e) writes `void` there too, for a method of the class itself;
- a method that every object answers, which a library may call on the class: `as_json`, `to_param`, `to_query`, `blank?`. Main asks this for a method of a concern and not for the class's own `as_json`;
- `init_with`, which nothing calls on a class: right;
- a call by a computed name (`send("page_#{name}")`), 5 forms. `void` says that no call by a name reads the value, so these are no fault.

Untyped, as it should be: a read in a method of the class, of the concern, of a module extended beside it, or of an action; by `super`, a test, a modifier, `private`, a string, a symbol, or a block.

At 589f3e3a8 the methods that every object answers and the value of a class are untyped. What is `void` there is the control, the calls by a computed name, and `init_with`. `object_methods.rb` holds 15 forms more: `inspect`, `to_yaml`, `to_json`, `in?`, `duplicable?`, `presence`, `instance_values`, `html_safe?`, and a class in a condition are untyped; `encode_with` and `psych_to_yaml`, whose value Psych drops or never asks of a class, and three classes with a dropped value are `void`. `try` is `void` though Active Support calls it on what it is given: it comes to Object by a module (`ActiveSupport::Tryable`), which the question about Ruby's own classes does not follow.
