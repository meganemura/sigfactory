# Templates and the raise that gives no value

An exit that ends with `raise` gives no value where nothing in the application answers `raise` or `fail`. The written text of a template is no Ruby (`<% raise TypeError %>` reads as the string "raise" in Ruby), so a change reads the compiled Ruby of each template in its place. Asked here: does the compiled Ruby show all that the text did?

```sh
bundle exec ruby -W0 verification/raising_pages/names.rb    # from a checkout: 52 pages, the names each takes from Kernel
bundle exec ruby -W0 verification/raising_pages/lent.rb     # 40 pages: modules lent to an object, superclasses, constants
RUN=load bundle exec bin/probe --checker scarp verification/raising_pages/lent_cases.rb
```

At a63aaf926 one is wrong and right on the base: a page that writes `@job.extend(<%= @name %>)`, whose result the application loads. The tag cuts the call in two, so no text says any more that a module nobody names is lent, and a def of a module that a Thread takes is written as if its `raise` never returned. A name that a tag prints in part (`:rai<%= "s" %>e`) is missed on both.
