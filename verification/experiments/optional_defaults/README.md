# When does an optional argument change an earlier binding?

Consider a method with an integer input and an optional string.

```ruby
def label(value, text = (value = "tea"))
  value.upcase
end
```

Calling `label(1)` returns `"TEA"`. Calling `label(1, "tea")` skips the
assignment and raises `NoMethodError`. Checking only the state after the
assignment would accept a call that fails. An explicit nil or false also
skips a default.

## What the proof covers

A mask has one Boolean per optional parameter. True means supplied.
Each initializer is a partial transition on the earlier bindings of
interest. Failure ends the run. The supplied branch leaves those bindings
alone. The postcondition describes what the body needs at entry.

`all_masks` proves that recursively checking both branches at each step
is equivalent to reaching a state satisfying the postcondition for every
mask of the right length. This includes successful completion of every
initializer that actually runs. A later write cannot repair an earlier
failure.

Independent optional keywords allow every mask. For a sequence of optional
positional parameters alone, supplied positions form a prefix. Checking
every mask is sufficient there but can reject an impossible case.

The model assumes fixed transitions in declaration order. It ignores the
supplied values, so it applies when those values cannot affect the tracked
state or the postcondition. It does not prove a Ruby parser, checker or
arbitrary method body correct.

## Reproduce

From the repository root run

```sh
(cd verification/lean && lean ../experiments/optional_defaults/Defaults.lean)
bundle exec ruby verification/experiments/optional_defaults/compare.rb
```

The script compares Lean predictions with actual calls using three defaults
that write a string, uppercase the current value, then write an integer.
It checks two starting values and three choices of supplied value across
eight keyword masks and four positional prefixes, including failures.
