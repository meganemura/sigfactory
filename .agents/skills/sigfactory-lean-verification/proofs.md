# Choosing a proof for a contract

Start with the promised result of a normal return. Identify what can supply
that result and which operations can change it. Keep the checker for one
observed run separate from the theorem for every application.

## A sequence of writes

Use Lean's `List.foldlRecOn` when each step preserves the same property of
the accumulated state. It gives the step proof membership in the original
list, so the premise can cover just the events that occurred.

```lean
example {S E : Type} (step : S → E → S) (holds : S → Prop)
    (allowed : E → Prop) (s : S) (start : holds s) (events : List E)
    (ok : ∀ e ∈ events, allowed e)
    (keep : ∀ t e, holds t → allowed e → holds (step t e)) :
    holds (events.foldl step s) :=
  List.foldlRecOn (motive := holds) events step start
    (fun t ht e member => keep t e ht (ok e member))
```

When a step needs a fact about a particular event, use its membership
directly. In `Strategies.named_traits_keep_it`, `each trait member` supplies
the bound for that trait alone. The step applies `one_more_trait_keeps_it`
to that bound and the running bound. No lemma about the tail is needed.

For `PlainText.kept_is_text`, the cache can be empty. Use “every present
value is text” as the invariant. For `ZonedReads.holds_times`, use `Times`,
with `made_times` for the start and `read_times` for the step.

When two folds track the same edits, use `List.foldl_hom`. For example,
`AttributeRead.history` projects a row to `present row.cell`. After
`symm`, prove that projecting one update gives one tracking step.

Check the starting state first. In `RichTextFragments.canonical_gives_a_fragment`
the input may be raw. The last successful step establishes the property,
so split off that step. For a trace of outputs, a final state alone says
nothing about earlier reads. Prove the property for each emitted value as
well, or track it in the accumulated state.

For a sequence of expressions, the heap can change between steps. See
`CoreRuby.go_eval`. Its local lemma `safeHere (List.subset_append_left ..)`
restricts the original write check to the first expression. For the next
one, `safeAfter hstab1 hdom1 (List.subset_append_right ..)` first uses
heap stability and domain preservation to recover the receiver’s class.

## A recursive evaluator

Use the induction principle Lean generates for the function. For example,
`induction slots using run.induct body env generalizing ids` in
`ExecutedSuper.actual` follows the guard that decides whether to call
`super`. In `SuperResult.replay`, `induction ids using eval.induct body old
generalizing t` follows the reads in the original environment.

## A result from one of several sources

For a reader, a choice or a fallback, show which source supplied a returned
value. Prove the desired property for each reachable source. For Ruby
`a || b`, only a truthy result of `a` reaches the caller directly. Keep
both nil and false in the case that evaluates `b`. A raise supplies no
normal result. Preserve any shared reads that must agree. Reuse a common
source theorem when the model already records these choices or doing so
removes a premise. A direct case split often suffices for a single lookup.

## Two lookups in a checker

In `Migration.compatible_implies_valid`, split on the operation once.
For every branch, `split at h <;> simp_all` handles the model lookup, then
the same step handles the column or association. Each miss contradicts
success. This leaves the checks specific to the member that was found.

## Can a premise go?

1. Check the theorem's binders, the constructors of the model, and the
   contract's `assumes`, `at_run_time` and guards. A missing outside write
   in the event type can enforce a restriction without a hypothesis.
2. Try a weaker statement. For a rollback, inspect which fields are copied.
   For an outside write, ask whether the value preserves the invariant.
   A replacement of the right class can still break identity or freshness.
   Keep a failing example for an invalid value and a passing example that
   the old restriction excluded.
3. Derive the original statement from the new one in Lean. Identify any
   Ruby check that still rejects the new case before reporting a reduction
   in the premises users rely on.
4. For closed examples try `rfl`, then `decide`. If string operations block
   reduction, try `decide +kernel` as in `Devise.lean`. Compare
   `#print axioms` before and after, including the callers. Check every
   importing file. `bin/lean-run` searches beside the file for project
   imports. For imports across folders use the build in `verification/check.sh`.
