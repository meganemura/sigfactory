# Writes in `initialize` that Ruby leaves out

An instance variable has no nil when every way through `initialize` writes it before anything reads it.

- `plain_cases.rb`: 51 bodies in which a write, a return, a break, or a read stands in a place that a walk of the body may pass over, for `bin/probe`. `a1` to `a3` are right.
- `at_random.rb`: random bodies, each a class of one plain project. Ruby runs each 150 times with chance in its conditions, and a reader that gave nil under a type without nil is printed: `CHECKOUT=<sigfactory> bundle exec ruby -W0 at_random.rb SEED 130`, about half a minute.

At fda096c2e, 8 of the 51 are wrong, and two seeds of `at_random.rb` print 6 wrong readers of 96 with a type. At 6cc885902 two of the 8 are right (`b19`, `b20`, an argument of a safe call) and no seed prints one. Six are left, wrong at both:

- a return in the target of a multiple write, `list[(return if one; 0)], @top = 1, 2`, in its receiver, or in a nested target (`b1`, `b2`, `b13`);
- a return in the class list or the target of a rescue (`b3`, `b4`);
- `super { break }` out of a constructor that yields before it writes (`b12`).

`targets_cases.rb` holds 23 more bodies, with the leaving place in a target, a class list, a pattern, or a block given to `super`. At 69360b366 none of the 51 and none of the 23 is wrong, nor any reader of seeds 5 and 6. `super { next }` loses its type there, though `next` leaves the block alone.
