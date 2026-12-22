# When a recursive call requires an interface member

Can a caller require a send that only occurs at the base case? For a
single argument and a single member, remove the paths that already sent
it. A remaining normal exit disproves necessity in the graph. On a finite
graph, start at all such exits and mark their predecessors until stable.
Outside the marked set, every finite normal path includes the send.

[RecursiveNeeds.lean](RecursiveNeeds.lean) proves this characterization
for the abstract edge relation via `certificate`. Its forward edges must
carry the same value. Every dynamically reachable target and every
possible normal exit, including a rescued exception or escaping block,
must be covered. Treat unknown transitions as possible skips. A graph
with no normal exits passes vacuously. Require separate reachability
evidence before presenting such a result as useful coverage.

[needs_depth.rb](needs_depth.rb) compares definition orders with exact
targets. On b2db9b55, for 2, 10, 11, 12 and 21 methods, the implementation
infers no title requirement in either base_only or bypass. With counter 2
the first reads title once and the second returns without it. With
counter 0 the second reads title too. The first has an abstract certificate
at any depth. The second admits a skipping path. Seeding every cycle with
a requirement without checking exits would be unsound.

Run `lean ../late_model/RecursiveNeeds.lean` from verification/lean and
`bundle exec ruby -Ilib PATH/needs_depth.rb` in the Needs checkout.
Ruby observations are examples. Neither graph extraction, Ruby dispatch,
nor generated RBS is certified here. The result concerns sends on normal
paths and does not imply that a missing member is the first error.

## Executable check

`accept graph region entry path` checks both a closed region and a path
to an ask. The path lists successors after the entry. `accepted` proves
that some modeled run asks and no modeled run skips. A pure cycle has no
finite witness. Missing or empty rows, edges escaping the region and
a possible skip reject the certificate. The examples also test a forged
path and a path that takes a cycle before asking. A rejected certificate
alone does not prove a bypass exists.

The path witnesses graph reachability only. An overapproximation can
contain infeasible paths, so concrete reachability still needs independent
evidence. Lean 4.36 reports the standard propext, Classical.choice and
Quot.sound for the executable checker theorem. The underlying abstract
certificate and relayMandatory theorems remain axiom-free.

## Concrete trace replay

Run `bundle exec ruby -Ilib PATH/relay_trace.rb` from the Needs checkout.
The test parses only the generated Relay fixture with Prism and matches
the exact method bodies above. TracePoint records the indices of methods
entered before the first title send and checks argument identity. The
script submits the graph, all indices and that path to Lean. It does not
derive the graph from the observed path.

On b2db9b55 the 60 comparisons passed (five chain lengths, two definition
orders, six scenarios). Thirty mandatory cases passed acceptance. Twenty
no-send cases were rejected. In ten more, the observed input zero *did*
call title, but the graph also admits an exit without it, so acceptance
failed as intended. These are synthetic comparisons only. The fixture
matcher, runtime trace, dispatch and graph serialization are trusted.
No proof of general AST translation or count of application slots follows.
