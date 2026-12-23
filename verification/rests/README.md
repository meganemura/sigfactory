# Rests, keyword rests, and delegates

`irun.rb` runs forms against the interface of a rest: `WRONG needs` says that a call ended with a value that the type refuses, `WRONG any` that a value was asked for a method where the type takes any value. `crun.rb` runs right code through `sigfactory check`. `drun.rb` runs delegates in a booted copy of the shop, which `mkshop.rb` makes, and prints the parameters that a delegate got beside a call that ran.
From the root of a checkout, in its bundle:

    ruby -W0 -Ilib verification/rests/irun.rb verification/rests/a.rb
    ruby -W0 -Ilib verification/rests/crun.rb verification/rests/h.rb
    ruby -W0 -Ilib verification/rests/drun.rb verification/rests/n.rb /tmp/a-new-folder

At commit ba9ee7b2a24fb39e66d8d79f2b8a6c8fb79d0a50, with scarp and Ruby 3.4.10:

- a.rb, g.rb: a block of the loop runs code that may leave the method (`yield`, a call of the block, a method that throws), and a later element is never asked.
- d.rb, g.rb: the values come back from a splat into another method, or from `map(&:itself)`, and are asked for more.
- b.rb: a method of Ruby that the project replaces (`Array#size`, `Symbol#to_proc`), a list changed through a block's binding, and `ruby2_keywords`.
- n.rb: a singleton def in a callback's block replaces the target, or a class below the giver declares the association again.
- h.rb: a rest whose places hold values of several classes makes `check` refuse code that runs.
