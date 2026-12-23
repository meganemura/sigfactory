# A body that a rescue cuts short

`x = "s"; bad; x = 1` inside a `begin` with a `rescue` leaves "s" in x where `bad` raises. The checkers join the value before the body with the last write in it, and say nothing of the writes in between, so `x` reads as `Integer | nil`.
A write counts only where no later write of the same local stands in the same body, or where all of them have one type. The body of a `rescue` modifier and of a def with a rescue is such a body too.

`cases.rb` holds 11 forms and three controls, for bin/probe.
