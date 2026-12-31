# What can a file tell us about a refinement?

With `using ::Patch` in scope, consider two calls in the same method.

```ruby
[1].each { @row = 1 }
[nil, 1].compact
```

Normally the block writes on the method's receiver and the second call
returns `[1]`. A previously loaded definition of `Patch` can refine
`Array#each` to run the block on another object via `instance_exec`.
Independently, it can refine `Array#compact` to return a string.

The checked text can even contain `module Patch; end`. Reopening a
module preserves its earlier refinements. Finding a matching constant
path in the checked files cannot establish that all its definitions
are visible. A nested `Other::Patch` shares only the last name.

## Scope

`greatest` characterizes the most permissive sound rule for certifying
a fact from any observation. The fact must hold in every world with
that observation. For example, fix the entire checked text and vary
only the preload. Any deterministic scan of that text gives the same
answer in all four worlds.

`source_only` specializes this rule to two Boolean observations for
one fixed declaration. The model allows all four preloads. Each fact
can be guaranteed exactly when the file leaves the refinement inactive.
This assumes ordinary core methods outside the two refinements and
no other changes to dispatch. Evidence ruling out a preload can change
what is safe to conclude.

The Ruby comparison checks these assumptions on small examples. It
runs each case in a fresh interpreter and places the preload before
the checked text. It checks both objects and the exact result before
comparing the two observations to Lean. The proof covers the model.
It does not verify Ruby dispatch or the behavior of a particular checker.

## Reproduce

From the repository root run

```sh
(cd verification/lean && lean ../experiments/refinement_preloads/Preloads.lean)
bundle exec ruby verification/experiments/refinement_preloads/compare.rb
```

Expect 24 agreements across three declarations, two activation choices
and four combinations of method definitions.
