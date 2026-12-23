# Scrub results

What a scrubber of an application gets from `super` when its class is below `Rails::HTML::PermitScrubber`.

- `scrub(node)` gives an `Object`: one of `Loofah::Scrubber::CONTINUE` and `STOP`, which are both `Object.new.freeze`.
- `scrub_attribute?(name)` gives true or false.

## Why it is right

`ScrubResults.lean` models the body of `scrub` for every answer that a subclass may give to `skip_node?`, `keep_node?`, and `scrub_node`: every way out names one of the two marks. `scrub_attribute?` ends in `!`, and Ruby's own `!` gives true or false for what the `include?` of any list gives. A file of the application that defines another `!` takes the type away, since the list may give an object that has it.

## What stays untyped

- `keep_node?` gives what the `include?` of the application's own list gives, and `tags=` takes any Enumerable, whose `include?` can be the application's.
- `scrub_attributes` ends in one of several calls of Loofah that change the node: a String, nil, or a list, by the way taken. Loofah drops the value.
