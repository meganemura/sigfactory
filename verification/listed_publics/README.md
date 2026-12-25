# A list of symbols that public takes

`%i[open close].each { |name| public name }` opens the methods of the list and no other, where Array has Ruby's own `each`. `cases.rb` holds other ways to change `each` and to write the block's parameter, for bin/probe.

At 6883cde36 `class Object::Array` and `[].class.class_eval { def each }` were not seen; at c68e4ff4 they are. `[computed].each(&method(:public))` is wrong on main too: `method(:public)` hands on a call whose name no rule reads.
