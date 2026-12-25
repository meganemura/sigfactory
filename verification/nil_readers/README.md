# Values of Ruby's own classes that hold a nil they were given

`StringIO.new(nil).string` is nil, though the signature says String. A result that reads such a value may keep its type only where nobody can have given the object a nil.

`cases.rb`: 24 ways to build a StringIO from a value that may be nil, 21 ways to read one (each with a value from outside and with a nil in sight), 52 other readers of Ruby's classes, and two right forms that must keep a type.

    bundle exec bin/probe --checker scarp cases.rb        # PART=0, 1, 2 runs a third

At 38e58784b none of 124 is wrong: 39 have a type that holds the value, 82 are untyped, one form raised, one asks for an interface that the probe cannot load. Both right forms keep `String`.
