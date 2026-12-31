# Zero-argument calls named method

Kernel#method requires one argument. A successful zero-argument call
can reach a data reader or an override instead. The arity mismatch
alone says nothing about the effects of that other implementation.

The Lean model separates evaluation of the receiver, dispatch and a
later invocation of the result. It assumes a standard arity error does
not write, a reader does not write and a later write requires an
invocation. Under those assumptions, ruling out writes by overrides
and invoked callables leaves the receiver effects unchanged. The two
witnesses show why both checks matter. The model describes individual
events and does not resolve Ruby dispatch.

The replay crosses four targets, three stored values, three uses and
two receiver effects. Of 72 traces, 18 raise an arity error. Ignoring
receiver evaluation, 28 successful traces have no write, 14 have only
a direct write, 8 have only a later write and 4 have both. Receiver
evaluation writes in 36 traces, including 9 that raise. Later calls
include a direct call and a block passed to map.

## Conditional measurement

Translate each library file separately under the three library
hypotheses. The trial treats a call named method with no argument node
and no block as an ordinary external call when the metadata check would
otherwise reject it. Receiver evaluation stays in the translation.
This assumes the external frame condition actually holds and that uses
of returned callables are accounted for separately. The trial does not
check those obligations. No product rule changes.

At f3593bf24 the 382 files have 775 havoc sites before the trial and
601 after it. Of the 174 net removals, 116 occur in the 32 files left
without havoc. The syntax audit in these files finds 133 such calls.
Matching byte offsets identifies 17 unvisited calls inside embedded
statements. The extra traversal visits interpolated string parts but
does not model arbitrary conversion hooks.

| Translation of those 32 files | Havoc sites | Typed results out of 636 |
| --- | ---: | ---: |
| Original | 116 | 0 |
| Trial | 0 | 13 |
| Trial with string parts | 0 | 13 |

The 13 results occur in 12 files. The measurement requires both trials
to agree on the class, method and type set. Six results are string,
three array, two boolean, one nil and one array or nil. The measurement
does not establish runtime correctness or gains for files analyzed
jointly or shipped types.

Run from the repository root

    (cd verification/lean && lean -E hasSorry ../experiments/zero_method/Zero.lean)
    bundle exec ruby verification/experiments/zero_method/replay.rb
    bundle exec ruby verification/experiments/zero_method/measure.rb
