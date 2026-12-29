# When does a shared source fix a result?

Base `45f3a80f4`. Run from the repository root.

```sh
ruby -W0 -Ilib verification/experiments/table_closure/chain/discover_test.rb
ruby verification/experiments/keystone_backbone/shop.rb
git submodule status
```

## Can agreement survive local filtering?

The existing guard test passed (2 tests in the file, 13 assertions).
Of eight assignments two survive. Guards vary and the result is String.
Dropping one implication admits (false, true, false).

In synthetic Shop, two copies X and Z share a product tag Y through
X = Y and Y = Z. A quote returns String for equal tags and Integer
otherwise. A local pass even removes values without support in each
individual table, in every direction, to a fixed point. This includes
ordinary forward propagation. Without a seed every value has support
in each incident table. The two copies nevertheless agree in every
solution. We count three tag positions and one result.

First seek a witness, then exclude each witnessed label separately.
Compare each completed search with Cartesian enumeration. The cap
counts visited prefixes per query. Each row below applies separately
at each domain size n from 2 through 8.

| Shop | Models | a Local | b Extra | c Varies | d Conflict | d Cut |
|---|---:|---:|---:|---:|---:|---:|
| Copies | n | 0 | 1 | 3 | 0 | 0 |
| Add Integer for last matching pair | n+1 | 0 | 0 | 4 | 0 | 0 |
| Drop either copy or the outcome table singly | n² or 2n respectively | 0 | 0 | 4 | 0 | 0 |
| Require Integer | 0 | 0 | 0 | 0 | 4 | 0 |
| Seed X with zero | 1 | 4 | 0 | 0 | 0 | 0 |
| Copies with five visits per query | n by oracle | 0 | 0 | 0 | 0 | 4 |

With two tags, removing X = Y admits (1,0,0,Integer).
A single additional row (1,1,Integer) suffices even with both copies.

## Which candidate extensions preserve the result?

For any nonempty set of tags and outcome relation R, possible results
are exactly the union of R(t,t) over tags t. Equality forces this
diagonal and each diagonal row extends by taking Y = t. Thus the union
must be a singleton. Off-diagonal additions cannot change it.
For three tags add any subset of the nine missing outcomes.
All 512 checks agreed. The 64 subsets avoiding the diagonal each gave
(a,b,c,d) = (0,1,3,0). The other 448 gave (0,0,4,0).
These are variations of one position. No frequency estimate follows.

A Ruby application needs faithful tag identity across both reads,
coverage of every normal dispatch and outcome including nil, and a
valid mapping of each label to a type containing its values. Mutation
between reads or an unlisted override can break the argument.

## Next measurement

All four pinned gitlinks are uninitialized here and no disposable
generated projects were found. Application counts are missing.
Can existing candidate tables retain a common source through two
transfers, or do they record only independent sets? Compare a shared
source to two independent reads before applying the diagonal test.

## Do shared sources force types in the four pinned graphs?

The source-only Chain::Source path works without generated projects.
For each of the four gitlinks at 06c45651f, read the URL from
.gitmodules and the exact commit from git rev-parse HEAD:verification/targets/NAME.
Fetch only that revision into a private bare repository, verify FETCH_HEAD,
and extract git archive FETCH_HEAD app into a fresh temporary root per pin.
Use only static parsing. No application code runs.

```sh
b=verification/experiments/keystone_backbone
ruby "$b/components_test.rb"
ruby "$b/components.rb" "$root1" "$root2" "$root3" "$root4"
```

Use branch and short-circuit edges, coarsen true and false to bool,
and leave a target unconstrained if any input stops or requires message
lookup. Count 3,984 lexical slots. Both readings use Graph.close on
these same rows. The comparison concerns source candidates only.

| Constraints | a Forward | b Extra | c Alternative | d Conflict | d Cut |
|---|---:|---:|---:|---:|---:|
| Agreement implies result | 200 | 0 | 3,784 | 0 | 0 |
| All inputs equal result | 199 | 81 | 3,692 | 12 | 0 |

For implication, assign every unresolved position the same fresh label.
If inputs agree on a literal-derived label, closure already fired.
If they agree on the fresh label, the output is unresolved too.
Two fresh labels therefore give two checked whole-graph witnesses.
This proves zero additional fixed positions for this semantics whenever
the domain admits both fresh labels. Sharing alone is insufficient.

For equations, solve each connected component separately. Along any
path equality forces one common label. Conversely any label satisfying
all component literals extends to every vertex. Excluding the first
solution therefore decides each position. Different literals give
a conflict, including one previously forward position across the
conflicting components. The full conjunction is inconsistent. The 81
are component-local conditional findings. Cartesian checks on 343
three-slot graphs agreed at all 1,029 positions.

The 81 comprise 63 methods, 11 fields and 7 parameters. Labels are
75 nil, 4 String and 2 bool. Adding a fresh class and allowing nil
at every position preserved all 81 individually. Removing all rows
with multiple inputs admitted alternatives at all 81. Disabling branch
and short-circuit extraction together retained 17 identical extras.
These controls change constraints separately from domain widening.

A minimal failure is a method returning either nil or an unknown
parameter. The equation forces the parameter to nil. A String argument
and a nil branch can coexist in Ruby. A shared lexical slot alone proves
neither a single runtime value nor a monomorphic type. No type is proposed
for release. Next, allow distinct inputs and their exact union at the
output. Can cycles or shared inputs force a union without monomorphism?

## Can exact unions rescue the 81?

Run on the same private roots.

```sh
ruby "$b/unions_test.rb"
ruby "$b/unions.rb" "$root1" "$root2" "$root3" "$root4"
```

Each slot ranges over subsets of the project's literal labels.
The empty set means no normal outcome. Each complete row takes
the union of its inputs. Opaque slots are free. Forward evaluation
waits for every input to be known. Count (a,b,c,d) = (211,0,3773,0),
including 11 forward unions of multiple tags. The same counts hold
with a fresh tag. All 81 equality extras vary under union semantics.

Iterate from empty everywhere and separately from the full set
everywhere, leaving free slots at their initial bounds. Monotonicity
preserves both bounds on every solution. Each changing sweep moves
at least one bit in one direction on a finite lattice. At convergence
both bounds are models. Equality decides invariance and unequal
bounds give two actual witnesses.

More precisely, the lower set consists of reachable literals along
input edges. For an unresolved slot, following unresolved inputs
reaches a free slot or repeats a vertex. The greatest solution keeps
the full set there and propagates it back along that path. Thus an
unresolved slot is fixed exactly when reachable literals exhaust
the domain. One fresh tag destroys every such extra.

For x = x union {A,B} and y = x, enumeration gives (0,2,0,0)
over A,B and (0,0,2,0) after adding C. The two models then assign
both positions either {A,B} or {A,B,C}. This concerns all fixed
points. A semantics requiring a least fixed point would change the
question. Actual branch coverage and dispatch remain open.

Next, can a dispatch table map multiple receiver tags, including
a residual unknown tag, to one result under explicit coverage
conditions? Compare known targets with an unconstrained residual.

## Can distinct dispatch targets agree on one result?

Use the same four private roots and enable receiver edges alongside
branch and short-circuit extraction.

```sh
ruby "$b/dispatch_test.rb"
ruby "$b/dispatch.rb" "$root1" "$root2" "$root3" "$root4"
```

Count distinct graph targets with at least one message edge. The
baseline is Graph.close. Each local query selects one input for a
normal outcome. For an unresolved receiver, enumerate lexical instance
definitions of that name. A closed body contributes its label. Any
unresolved body or opaque ordinary input admits every label, including
at least two distinct labels. An empty owner list contributes no
witness in the restricted experiment. In the open experiment add an
opaque owner to every unresolved dispatch, even those with no match.

These are separate projections for individual slots. No requirement
couples the chosen receiver across queries. A lexical definition
need not be reachable. The projected models do not establish that a
choice extends to a whole-program execution.

| Projection | a Forward | b Extra | c Alternative | d No model | d Cut |
|---|---:|---:|---:|---:|---:|
| Single input, lexical | 0 | 1 | 35 | 74 | 0 |
| Multiple inputs, lexical | 0 | 4 | 60 | 9 | 0 |
| All, lexical | 0 | 5 | 95 | 83 | 0 |
| All, open | 0 | 0 | 183 | 0 | 0 |

The single true result has one owner. Resolving a singleton inventory
in the baseline moves it to a. All five single-input queries with
multiple owners have an opaque candidate. Each of the other four
extras (three String and one nil) omits an entire input because its
lookup is empty. All five individually admit an alternative on opening
lookup. In total 131 slots have a missing path. Of 52 without one,
51 have opaque inputs. No multi-owner agreement was demonstrated here.

For any nonempty projection, excluding a witness label fails exactly
when every feasible branch and owner offers only that label. Adding
owners preserves it exactly when each added normal outcome has that
same label. In Shop two price bodies return String, giving (0,1,0,0).
Changing one to Integer or adding an opaque owner gives (0,0,1,0).
A fallback String alone can look fixed when an unlisted price method
actually returns Integer. Exhaustive checks cover 364 lists of zero
to five bodies over two labels plus unknown. Ruby transfer needs
complete lookup including overrides and dynamic methods, valid body
summaries, and coverage of all normal paths.

Next, distinguish missing lexical bodies from known bodies whose result
depends on an argument. Can substituting a call's actual argument recover
agreement across owners? Challenge it with an omitted implementation
and an argument rebound before return.

## Do actual arguments explain the opaque bodies?

Use the same four source roots and receiver mode as above.

```sh
ruby "$b/arguments_test.rb"
ruby "$b/arguments.rb" "$root1" "$root2" "$root3" "$root4"
ruby "$b/producers_test.rb"
ruby "$b/producers.rb" "$root1" "$root2" "$root3" "$root4"
```

Attach each call to its graph edge by object identity. For a unique
definition with required positional parameters and just one direct
parameter read as its body, substitute the corresponding literal
argument. Keep unknowns for mismatched arity, splats, keyword hashes
and nonliteral actuals. A lexical match alone says nothing about
whether Ruby invokes that body.

Of 205 message edges at 183 positions, 82 had arguments, 32 had a
recognized literal argument and 23 had arguments and a candidate owner.
Only one of 2,077 lexical instance method keys met the projection
condition. It matched zero queried positions. Counts (a,b,c,d) stayed
(0,5,95,83 empty) under lexical lookup and (0,0,183,0) after adding
an opaque implementation at every position. All five extras vanished.

In Shop with two possible implementations and exact positional binding,
the set of results is the image of their selected indices under the
actual argument labels. Each implementation supplies one witness.
Selecting different indices still gives (0,1,0,0) for two Integers.
String and Integer instead give (0,0,1,0). Reassigning the first
parameter to 1 before returning it defeats substitution of a String.
The body check rejects this case. All synthetic extras disappear
with an opaque implementation. Coverage must include indirect changes
to argument binding and method replacement.

## Can complete producer paths supply a receiver family?

Follow source edges from each receiver until reaching a closed label
or a literal. Preserve an opaque alternative for missing inputs, nested
unresolved dispatch and revisited slots. Use the previous literal
substitution for projections and the closed body label otherwise.
Each branch can supply a normal result. The same lookup and body
premises still apply, including exact dispatch for a label.

Six receiver occurrences had a complete singleton summary, five had
one known label plus an opaque alternative and 194 had only the
opaque alternative. No complete family had two labels. At 183 positions
(a,b,c,d) was (0,0,183,0) both before and after adding an unknown
implementation. The direct receiver rows included 40 occurrences
blocked solely by the receiver reason among stop kinds, 30 by missing
visible calls and 21 by local binding.

In Shop, a choice of two constructors with String price bodies gave
(0,1,0,0). An external producer, an unresolved recursive producer or
a further opaque price implementation each gave (0,0,1,0). Treating
recursion as opaque is conservative. This experiment establishes no
runtime coverage or product signature.

Next, among the 21 local binding stops, how many have one dominating
assignment whose right side preserves the receiver family? Challenge
any recovered result with a conditional overwrite and a block capture.

## Does a dominating local assignment recover a receiver family?

Run on the same private roots. Keep the original 183 result positions
even when a replacement introduces another send.

```sh
ruby -Ilib "$b/local_paths.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Select the receiver sources whose only stop kind is local_binding.
There are 21 message edges and 17 distinct source slots. Reuse the
existing Chain::Locals substitution map on the same Prism tree. Apply
it only to those slots. A single direct write in an earlier sibling
statement must finish before the read. The check excludes visible
competing writes, captured reads and recognized reflection. Binding
identity and absence of hidden writes remain premises.

Four slots serving four edges changed. Two stopped on another receiver,
one on an external constructor and one transferred a partial family
with one known label. None obtained complete coverage. Across the
183 positions (a,b,c,d) remained (0,0,183,0) before and after the
change and after adding an opaque implementation. No search cutoff.

The other 17 edge occurrences split into ten block inputs, two required
keywords, two captures, two scope or statement order failures and one
multiple-write case. The ten block inputs came from calls on four
call results, four fields and two locals. None used a literal array
receiver. These are repeated uses, not distinct definitions.

In Shop, assigning a choice of Book or Pen before returning the local
gave (0,1,0,0) for the price query because both bodies return String.
Adding an opaque implementation gave (0,0,1,0). A single Book instead
gave (1,0,0,0) before widening. A conditional overwrite or a write
from a block left the result variable. A sole conditional initializer
also failed the dominance check. Without the check the skipped write
can leave nil. A returned local alone cannot establish receiver identity.

Next, can the ten block inputs be linked to explicit yield arguments
in visible bodies? Distinguish missing bodies from incomplete yield
coverage and challenge any agreement with a second yield site.

## Can visible yields cover the ten block inputs?

Keep the previous graph and attach the block call and parameter name
to each stopped edge by identity. Use the same private source roots.

```sh
ruby -Ilib "$b/yields.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Ten uses at ten result positions point to seven source slots. Six
lack any same-name lexical instance body. The seventh matches one
owner with a single visible yield of self. The read is the second of
two plain required block parameters. No direct to_ary definition was
found on that lexical owner. Inheritance, dynamic conversion, receiver
identity and the actual dispatch target are open. Preserve an opaque
alternative in each case. Both before and after adding an unlisted
implementation, (a,b,c,d) = (0,0,10,0). No search cutoff.

For context, the instance definition inventory contains 14 bodies
with 20 syntactic yield sites. Three bodies contain multiple sites.
Zero sites supply exactly one recognized literal. These are syntax
counts and do not establish callback reachability.

In synthetic Shop, use a direct one-parameter block and parameterless
bodies made of one-argument yields. Assume ordinary constructors,
complete lookup, unchanged bindings, and an initialized field whose
writes are covered. Book and Pen yield sites have distinct receiver
tags but both price bodies give String. This gives (0,1,0,0) for price.
Changing the second producer to Coin with Integer price, leaving it
unknown or widening to an opaque implementation gives (0,0,1,0).
All visible writes are included even when a later one may supersede
an earlier one.

## When does a second block parameter stay fixed?

For ordinary two-parameter blocks, consider all feasible argument tuples
after decomposition. Project index one, padding short tuples with nil.
With a nonempty family the second label is invariant exactly when this
projection is constant. Every tuple witnesses its projected label.
One scalar self alone would pad with nil. A conversion returning
[book, "price"] instead binds String. Absence of a local conversion
definition cannot exclude the latter.

Compare label exclusion with Cartesian enumeration on all subsets of
six synthetic tuples. Four project to nil, one to String and one to
Integer. Against a baseline without tuple propagation, 17 subsets give
(0,1,0,0), 46 give (0,0,1,0) and one gives (0,0,0,1 empty).
An opaque tuple makes all 64 variable. These are parameter projections,
separate from the ten application results.

Next, can a common result survive an opaque input when the continuation
discards that input? Compare independent constant returns with returns
that preserve a callback value, including nonlocal exits.

## Can a discarded callback value leave a result invariant?

Use the same private roots. Count unique lexical method keys with one
body, excluding initialize. A callback here is a syntactic block or yield.

```sh
ruby -Ilib "$b/continuations.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Retain Chain::Source forward answers as conditional premises. For
unanswered slots enumerate the implicit tail alternatives of if and
unless (including missing nil branches) and every explicit return,
even inside a block. Unsupported expressions contribute a free label.
Treat nested definitions, lambdas, ensure and retry as opaque. Each
syntactic exit is a separate possible witness. This overapproximation
can include unreachable exits. A model witness need not be executable.

| Cohort | a Forward | b Extra | c Alternative | d Empty or cut |
|---|---:|---:|---:|---:|
| Block or yield | 10 | 0 | 404 | 0 |
| Other methods | 123 | 1 | 1,724 | 0 |

All 13 methods with return inside a block remained variable. Among
22 methods containing yield, one was forward and 21 variable.
The sole control extra has one explicit return and two true exits.
Enlarging the result domain with nil, Integer and a fresh class
preserved it. Adding a free exit destroyed it. Replaying the existing
Chain::Exits closure also found true. No extra here survived that
stronger baseline. This compares the candidate individually.

In synthetic Shop a discarded yield followed by a String gives
(1,0,0,0). Returning the yield itself gives (0,0,1,0). A distinct case
is a block with a conditional nonlocal return of one String followed
by a method tail returning another String. Both original closures miss
this position. It gives (0,1,0,0) and survives the wider result domain.
An extra opaque exit, replacing the early String with an Integer or
using bare return each gives (0,0,1,0).

For a nonempty set of ordinary method outcomes, invariance requires
every possible exit to offer only the same label. A discarded input
can vary arbitrarily if it affects only exit selection and all exits
agree. This requires correct return ownership, coverage of control
transfers including callbacks, and no overriding cleanup. It establishes
neither termination nor reachability of a normal result.

Next, split the 13 block-return methods by the missing evidence on
their explicit exits and tails. Can the existing closed graph supply
both labels when one expression is a nonliteral call?

## Do unresolved calls hide agreement at block returns?

Keep the 13 methods containing a return inside a block. Query each
exit expression separately against the frozen Chain::Exits closure.
Do not feed probe answers back. Compare exact labels with the graph's
existing convention that true and false together inhabit bool.

```sh
ruby -Ilib "$b/exit_inputs.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Of 28 explicit exit alternatives, ten had labels, including bare or
implicit nil. Twelve depended on unresolved method results, five on
external calls and one on an unknown receiver. No nonliteral call
was resolved. Five methods had complete explicit labels. Four of
these lacked a tail label. Eight lacked both complete explicit and
complete tail information. Five tails involved block calls.

| Observation across 13 methods | a Forward | b Extra | c Alternative | d Empty or cut |
|---|---:|---:|---:|---:|
| Exact literal label | 0 | 0 | 13 | 0 |
| Boolean type, original closures | 0 | 1 | 12 | 0 |
| Boolean type, replay with all five exits for the candidate | 1 | 0 | 12 | 0 |
| Boolean type, add an arbitrary result exit | 0 | 0 | 13 | 0 |

The only complete method has four literal explicit returns and one
literal tail. Both truth values occur in the projection. Neither
original closure supplied a type. Chain::Exits recorded hidden_return.
The previous exact-label measurement therefore missed an invariant
at the type level. This revises the interpretation of the earlier
zero while retaining its exact-label count.

For a nonempty set of feasible exits E with outcome sets V(e), bool
is fixed under the Boolean projection exactly when every outcome in
their union is true or false. A different outcome supplies a witness
against bool. Conversely either truth value projects to bool. Check
nonemptiness of the union separately. This argument is conditional on
the listed labels representing all normal returns.

Cross six possible callback labels with five exit indices and six
result candidates. The literal equality at the chosen exit leaves
30 models. Excluding bool leaves zero. Adding one opaque exit admits
nil. Shop controls replace a return with an Integer, nil or an unknown
call, or leave an implicit nil branch. Each destroys agreement.
A closed Boolean helper instead preserves it.

A forward join supplied with the five labels also decides bool. The
observed gain comes from representing the missing exits. It gives
no evidence of an advantage over propagation with the same explicit
join. The model allows unreachable exits and assumes correct method
identity, return scope and ordinary control. It proves neither normal
termination nor the existence of both truth values in execution.

Next, on the same explicit relations, can correlations between guards
and return values exclude a non-Boolean path that an ordinary join
retains? Compare stable local guards with intervening assignments and
independent callback invocations.

## Can equal guards defeat local consistency on the same constraints?

Run on the same four private source roots.

```sh
ruby -Ilib "$b/guards_test.rb"
ruby -Ilib "$b/guards.rb" "$root1" "$root2" "$root3" "$root4"
```

Consider this synthetic Shop method.

```ruby
def shop(flag)
  return true if flag
  flag ? 1 : false
end
```

Let g denote truthiness. Let A be the early type, B the type of the
second true arm and C the type of the second false arm. The two tables
are t = if g then B else C and r = if g then A else t. Here t is a
hypothetical fallback label. No unexecuted expression needs to run.

Apply support filtering in both directions in each table until stable.
Both guard values survive. Both fallback labels have support in the
outer table. The result domain is {A,B,C}. In particular the outer
table supports B with g false and t = B. When B differs from C, that
pair has no support in the inner table. Joining the very same tables
on both shared variables gives exactly {A,C}. Hence a result fixed
only globally occurs exactly when A = C and B differs. In Shop the
type is bool even though both truth values occur.

Exhaust all 125 triples over bool, Integer, String, nil and Other.
Each has two full models. Check the result against the first witness
and exclude its label. Counting just the result in each experiment,
(a,b,c,d) = (5,20,100,0). All 20 extras survive adding a fresh type
to the unreachable true arm. Each loses invariance if that type is
possible on the reachable false arm. Splitting the guard permits the
first read to be false and the second true. A reassignment or a second
independent callback can realize this counterexample. A block write
also disables sharing. An unknown dead arm is harmless. An unknown
live arm admits alternatives.

### Source comparison

Use unique non-initializer bodies with at least two if or unless nodes.
Compile explicit returns and tail branches to a decision tree. An
unhandled return makes the result opaque. Treat unsupported expressions
as free labels. The local pass unions both children. The exact pass
retains guard bindings on each path. Share only depth-zero local reads
without any syntactic write, nested scope or recognized reflection.
This assumes binding identity and no hidden mutation. Other predicates
are independent. This experiment has its own baseline and cohort.

Of 298 methods, (a,b,c,d) = (14,0,284,0). Only one method repeated an
eligible local predicate syntactically. No repeated guard survived on
a single supported result path. No candidate narrowed. This is a
coverage limitation of this fragment. The 20 extras above are synthetic.

Next, include short-circuit expressions. Can the truthiness of a value
that reaches the right operand also constrain a later local read?
Retain false and nil separately until after testing reachability.

## Can a short-circuit result depend on reading the same local twice?

Run on the same pinned source roots.

```sh
ruby -Ilib "$b/short_circuit_test.rb"
ruby -Ilib "$b/short_circuit.rb" "$root1" "$root2" "$root3" "$root4"
```

For Shop use `(x && a) || (x ? b : c)`. Let T map true and false
to bool and keep nil separate. Follow Ruby's operand selection before
applying T. Include both truthy and falsey inputs. For a truthy a,
truthy x yields a and falsey x yields c. Independent reads additionally
permit b. For a falsey a the right operand of || always runs and both
models admit b and c. Thus the exact condition for an extra fixed
result is truthy a, T(a) = T(c) and T(b) different from T(c).

Exhaust all 125 triples of false, nil, true, 1 and a String. Check
the path evaluator against Cartesian selection with one input and
with separate inputs. This checks the finite semantics. No application
code runs. Counting one result per triple, (a,b,c,d) = (20,14,91,0).
Every extra survives adding a fresh truthy input label and replacing
b by a free label. Independent reads lose all 14. In the minimal
counterexample x is false first and true second. Replacing a truthy
Integer with false also makes the previously excluded String reachable.

The input domain itself matters. For x && true, restricting x to
Boolean values gives bool by ordinary propagation. Adding nil admits
nil. For x || 1 both false and nil select the Integer. Collapsing
false into bool before operand selection loses the distinction
between returning the left value and evaluating the right side.

### Source coverage and early returns

Use unique non-initializer bodies containing && or || anywhere.
Evaluate tail expressions, parentheses, branch predicates and simple
top-level guarded returns. Other expressions are free. Unhandled return
sites make the result free. The local pass forgets read bindings.
The exact pass carries the same depth-zero local on the evaluated
path under the preceding stability checks. Results are conditional
on ordinary control flow, unmodified bindings and complete label
abstraction. Only the result position counts.

| Fragment | a Forward | b Extra | c Alternative | d Empty or cut |
|---|---:|---:|---:|---:|
| No explicit returns | 3 | 0 | 323 | 0 |
| Simple guarded returns | 2 | 0 | 62 | 0 |
| Remaining opaque returns | 0 | 0 | 39 | 0 |
| Total | 5 | 0 | 424 | 0 |

Treating all 103 methods with returns as opaque gave (3,0,426,0).
Of 429 methods, 216 repeated a depth-zero local name somewhere and
96 repeated a syntactically eligible name. None reached a second
shared read along an evaluated result path. The zero gain therefore
does not test the precision of correlation on a live application pair.
Shop controls with an early return and a subsequent short circuit
did reach such pairs. Reassignment disabled sharing.

Next, classify the 96 methods by where reuse disappears. In particular,
can a value read as a predicate also occur inside the receiver of a
tail call? Compare a free receiver result with an explicitly supported
identity transfer and a replacement implementation.

## Where do the 96 repeated reads disappear?

Use the previous 96 methods, the same stability filter and the same
four pinned source roots. Count a method once per comparison.

```sh
ruby -Ilib "$b/read_sites.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Five methods stopped at unsupported returns. In the other 91, record
read sites under expressions visited by the evaluator, including the
syntax under a free call. Take the maximum visited count per repeated
name in each method. Twelve methods had zero, seven had one and 72
had at least two. These are syntax visits across paths. They do not
imply two reads in one execution.

Of 328 repeated occurrences in those 91 methods, 111 were inside
receiver expressions, 75 inside argument lists, 25 under other
opaque expressions, 106 unvisited and 11 direct. Six methods had
both a direct read and a receiver use of the same name. In 39 a name
occurred at least twice under receivers. The groups can overlap.

All five passes gave (a,b,c,d) = (2,0,94,0). Apply each change
independently to simple explicit receivers without arguments, blocks,
safe navigation or assignment.

- Free call results gave no shared read on a path.
- Receiver identity for itself and freeze applied in one method and
  recovered no repeated read. The hypothesis needs ordinary lookup.
- Conventional nil? and ! semantics applied in 15 and recovered one.
- Sharing the result of the same message sent to the same stable
  local recovered no repeated call. This would require determinism.
- Pretending every eligible call returns its receiver applied in 43
  and recovered six. This intentionally unrealistic control measures
  sensitivity. No additional result was fixed even then.

## Which receiver behavior actually suffices?

For Shop evaluate `(x && 1) || (x.tag ? "bad" : 2)`. The method
call is reached only for nil and false. With truthy inputs also
present, Integer is fixed exactly when both reachable receivers
produce only falsey outcomes. A local evaluation that forgets x
additionally admits String exactly when some receiver can return a
truthy value. This needs no identity on truthy receivers.

Enumerate every total function on nil, false, true and 1. Compare
independent and shared receiver selections over the same table.
Of 256 functions, (a,b,c,d) = (16,48,192,0). There are four choices
for the two falsey rows together and twelve ways for at least one
other row to be truthy. All 48 survive adding a fresh truthy receiver
with a truthy result. Replacing the nil row with true loses all 48.
An unconstrained replacement also loses the synthetic itself result.
This is a finite normal-result model. It assumes stable reads and
complete dispatch behavior for the receivers actually reached.

Next, do opaque calls on these paths obscure a fixed result even
when the receiver is known? Track the six repeated reads in the
last control and vary one result relation at a time. Separate
missing correlations from unrelated free tail alternatives.

## Can changing one call relation explain the six repeated reads?

Use the six methods from the previous identity stress control and the
same four private roots. Vary one syntactic call at a time. Keep the
other simple calls as identity, then repeat with those calls free.
Opaque calls have a single unrestricted input category. A simple call
has seven possible receiver labels. Every input must admit a result.

```sh
ruby -Ilib "$b/call_tables.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

### Exact test for a single site

Let B contain complete result types from paths bypassing the site.
Evaluate a table with only one pair (x,y) enabled and collect the
complete result types, including B. For a target T retain the pair
exactly when that collection is a subset of {T}. The empty set passes
this check. Require a nonempty retained row for each x and at least
one complete witness after joining the rows.

This gives the largest admissible table for T. Each modeled path
consults this site at most once, so its witness uses either no pair
or one pair. The union over the enabled pairs therefore recovers all
outcomes. Any total subtable preserves the bound. Local propagation
is monotone under row deletion. If even the largest table is forward
fixed, no total subtable can give an extra for T. The argument does
not cover a site repeatedly invoked with shared state.

### Results and controls

The unchanged stress model has (a,b,c,d) = (0,0,6,0). Replacing
identity calls with free results also gives (0,0,6,0). The following
counts measure sensitivity to hypothetical tables, with no inferred
application contracts.

| Other simple calls | Multiple bypass types | No total table after row checks | Possible sites |
|---|---:|---:|---:|
| Identity | 15 | 8 | 8 |
| Free | 17 | 6 | 8 |

Of 31 sites in the identity comparison, eight admitted one target
each. Six tables were forward fixed and two gave an extra bool at
the same method. These eight separate interventions give (6,2,0,0).
The two extras survive extending the domain with a fresh label while
retaining every original allowed pair. Both lose fixation when every
pair is allowed or the other calls are left free. Constant replacements
can force agreement but remove the extra relative to forward evaluation.
Recomputing all maximal tables with other calls free left zero extras.
By method, three admit no fix at any tested site. With identity, two
admit only forward fixes and one admits an extra. With free calls,
all three fixable methods admit only forward fixes.

In Shop use `(x && true) || (x.tag ? nil : false)` on nil, false
and true. Exhaust all 343 tables with nonempty rows. Cartesian
enumeration and the row test agree throughout. The two falsey inputs
must exclude true from their output rows. Thus 3 × 3 × 7 tables
fix bool. Of these 3 × 3 × 3 are forward fixed. The totals are
(27,36,280,0). Adding true to the nil row supplies a counterexample.
No dispatch or purity premise has been established for Ruby.

Next, separate the bypass cases by whether two conflicting witnesses
remain when opaque expressions take a single common value. This tests
which conflicts depend on independent unknowns.

## Do bypass conflicts require independent opaque values?

Keep the preceding six methods and 31 syntactic calls. Use a table
with no allowed pair at the selected call. This removes the modeled
paths that consult that call. One site is hidden inside an opaque
expression in free mode. Its apparent bypass is an abstraction of
the enclosing expression. No runtime avoidance is claimed.

```sh
ruby -Ilib "$b/bypass.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

For each common opaque label u let B(u) be the bypass result types
with every opaque expression returning u. Stable locals still vary.
A common-label conflict exists iff the union of B(u) contains two
types. Separate a conflict inside one B(u) from one needing distinct
choices of u. Start with the previously conflicting sites only.

| Other simple calls | Within one choice | Only across choices | Fixed | Empty |
|---|---:|---:|---:|---:|
| Identity stress | 12 | 3 | 0 | 0 |
| Free | 1 | 15 | 1 | 0 |

For identity, eight sites conflict under every pin. Across the 105
site and label combinations, 68 conflict, 30 are singleton and seven
empty. For free calls the 119 combinations split into 5, 94 and 20.
For the common-label bypass comparison (a,b,c,d) is (0,0,15,0) and
(0,1,16,0) respectively. The nil singleton survives a fresh label
but restoring the call paths gives different results across pins.

For whole methods the independent baseline is (0,0,6,0) in both
modes. Artificial sharing gives (0,1,5,0) in each. The bool result
survives an eighth label and grouping by syntax kind. Splitting by
expression text instead admits all six original types in each mode.
Even equal text would require separate evidence for equal outcomes.
No new application type follows.

### Two opaque labels suffice for this fragment

For free and identity calls the evaluator only tests truthiness or
passes an operand through. On any witness path replace every opaque
truthy value by one truthy representative and similarly for falsey
values. If the result comes from an opaque operand, use its original
label as the representative of its class. This preserves both path
and result. The reverse inclusion holds by restriction. Thus the
union over the 21 two-label subsets recovers all independent result
types. Checked on every selected bypass and whole method in both modes.
This argument excludes nil-specific dispatch and arbitrary lookup.

Shop shows why one label can fail. With a() ? (b() ? 1 : nil) : 2,
a shared label forces Integer. A truthy first value and falsey second
value admit nil. Additional Cartesian checks cover all pairs on a
four-input conditional with short-circuit fallback.

Next, test how this bound changes when a predicate can distinguish
nil from false. Seek a minimal three-label witness and compare the
result with the existing predicate pass on the 96 methods.

## When does nil? require a third opaque label?

Use the same four roots. Apply the preceding predicate pass with
ordinary nil? and ! behavior. Restrict only free opaque operands.
Stable locals retain their own domain and literals remain exact.

```sh
ruby -Ilib "$b/predicate_domains.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Define width as the least k for which the union over every k-element
subset of the seven opaque labels recovers the full type set. Each
occurrence chooses independently within the subset. In synthetic Shop
consider this expression.

```ruby
(a().nil? && !(b() && nil).nil? && c()) ? 1 : :ok
```

The first test accepts only nil. The middle test accepts only false,
because a truthy operand yields nil and a falsey operand passes through.
The last test accepts only truthy values. Exactly five of 343 assignments
reach Integer. Every pair misses it, leaving an apparent Symbol singleton.
Adding a fresh truthy candidate preserves this discrepancy. Three opaque
reads are minimal by the number of distinct labels a witness can use.
Across all 27 ordered triples of these three tests, width equals the
number of distinct required classes. Six require three, 18 require two
and three require one. Checked against Cartesian enumeration.

### Why three representatives suffice

Replace any opaque truthy operand by a fresh marker. Keep nil and false
distinct. All three tests and operand selection are preserved. If an
opaque truthy operand reaches the output, the marker identifies it.
Expand that marker to every truthy type, including bool for true.
Conversely each expansion is witnessed by replacing the marker with
the chosen truthy value. Literal and predicate results must never be
expanded this way. This argument assumes a common unrestricted domain
at each opaque site and no operation observing finer distinctions.
Overridden predicates or a class-sensitive lookup can violate it.

### Application comparison

| Cohort | Width 1 | Width 2 | Width 3 | a Forward | b Extra | c Alternative | d Empty or cut |
|---|---:|---:|---:|---:|---:|---:|---:|
| Repeated eligible reads | 84 | 12 | 0 | 2 | 0 | 94 | 0 |
| All short-circuit methods | 380 | 49 | 0 | 10 | 0 | 419 | 0 |

The first group is contained in the second. Of the 15 eligible methods
where the predicate pass applied, 11 needed one label and four needed
two. The full cohort includes 39 unsupported return shapes treated as
free results throughout. The marker pass and the union of the five
triples containing nil and false each reproduced all 429 type sets.

One-label restriction produced six false singletons among the 96 and
22 overall. In all 22 a mixed truthy and falsey pair admitted an
alternative. No pair of the same truthiness did. This counts a defect
of the restricted model. No application signature follows.

Next, test unequal opaque domains. When two truthy sources can return
different classes, can the marker retain source identity and expand
only the returning source's domain? Challenge the change with a
non-returning source that admits a competing label.

## Which opaque source supplied the result?

Use the same four pinned roots and ordinary predicate assumptions.

```sh
ruby -Ilib "$b/source_domains.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Give each free expression s its own nonempty domain D(s). Keep false
and nil exactly when present. Replace the truthy alternatives by a
marker carrying s, omitting it if there are none. At the output expand
a surviving marker only to the truthy members of D(s). This is exact
for independent free expressions observed only by truthiness, ordinary
nil? and !, and operand selection. Map a concrete path to its marked
path. Conversely choose any permitted truthy value at the returning
source. This preserves every predicate and returns that value. The
argument requires no further constraints between opaque expressions.

Compare with expanding any returned marker from a pool of sources.
If a marker returns, pooling is exact iff every truthy label in the
pool already occurs in the exact result. If no marker returns,
pooling has no effect. Compare all sources reached by the local pass
with just those visited on feasible paths.

### Two different sources of spurious alternatives

Use all 15 nonempty subsets of nil, false, Integer and String for each
of a(), b() and c(). Check every marker result against Cartesian
enumeration. Counts refer to separate domain assignments.

| Shop expression | a Forward | b Extra | c Alternative | d Empty or cut | Singleton lost by pooling | Lost with visited pool |
|---|---:|---:|---:|---:|---:|---:|
| `(x && a()) || (x ? b() : c())` | 20 | 28 | 3327 | 0 | 16 | 0 |
| `a().nil? ? b() : c()` | 508 | 0 | 2867 | 0 | 128 | 128 |

In the first expression take both truthiness choices of a stable x.
An extra occurs exactly when a and c are the same single truthy type
and b admits another type. All 28 survived widening b to the full
seven labels. Each lost fixation when a fresh truthy type was added
to either a or c. Pooling included unreachable b and added spurious
labels in 112 assignments, losing 16 extras.

In the second expression a is evaluated but its value cannot return.
With a in {nil, String} and both branches Integer, pooling incorrectly
adds String. Including only visited sources still added spurious
labels in 800 assignments and lost 128 forward singletons. Keeping
the returning source matched enumeration in all 6,750 checks.

### Application controls

For 429 methods initially constrain opaque ordinary calls only when
the existing lexical closure supplies a type. No visited opaque call
was restricted. Counts stayed (10,0,419,0). Then give array, hash,
float, interpolated string and regexp literals their syntactic class
as a conditional shape control. Thirteen methods received restrictions
and nine had differing source domains. Counts became (14,0,415,0).
Both pools added labels in two methods and lost zero singletons.
Source markers reproduced the uncompressed sets throughout. These
shape assumptions are experimental. No application type was accepted.

Next, test the independence premise. When two sources share a choice,
can a marker expand to a label whose originating branch is incompatible
with the return path? Compare separate domains with paired alternatives.

## When does a shared choice defeat source-only expansion?

Use the same four private roots.

```sh
ruby -Ilib "$b/paired_test.rb"
ruby -Ilib "$b/paired.rb" "$root1" "$root2" "$root3" "$root4"
```

Let R be the possible argument pairs for a || b. Work with exact
labels. Take the union of truthy first components and second components
from rows with a falsey first component. Each member is realized by its
own row, and every row contributes exactly one such result. Thus a
nonempty relation is fixed at T precisely when all those labels are T.
The independent forward pass additionally admits every second component
whenever some left label is falsey. An extra requires a falsey left
and some different second label paired only with truthy left labels.

A marker for the right source must expand using rows compatible with
the falsey guard. With (Integer, String) and (nil, Integer), the only
result is Integer. Expanding the right truthy marker from all right
labels adds String. A single row cannot exhibit this failure.

Enumerate every subset of the 16 pairs over nil, false, Integer and
String and check against direct operand selection. Across 65,536
relations (a,b,c,d) = (48,84,65403,1 empty). Source-only expansion
added labels in 768 cases and lost 48 of the 84 extras. For every
extra, adding (T, Fresh) preserved T. Adding (nil, Fresh) or taking
the product of the two marginals admitted an alternative. No cutoff.

### Are complementary keyword arguments enough?

For rows (x,nil) and (nil,y) with x and y ranging over two nonempty
domains, an extra requires both domains to be the same truthy singleton.
A falsey x would contribute nil, already available in the local fallback.
Check all 225 domain pairs over the same labels. Counts are (3,2,220,0).
Both extras survive an arbitrary hidden second label paired with the
fixed truthy first label. Both disappear on adding (false,nil).
Shop with two nil defaults and calls supplying just one Integer each
has (0,1,0,0). An unknown caller gives (0,0,1,0).

### Static coverage

Of 315 logical OR nodes in 239 unique non-initializer bodies, two
read two distinct depth-zero locals directly. Both pairs are formal
parameters. Use Chain::Binding.match to retain the tuple per lexical
call, including defaults. One expression has a visible reassignment
and its only call has forwarding. Admit all pairs. At the other,
all seven matched calls supplied nil on one side. Six opposite sides
read fields without a closed label and one reads self. Model self as
truthy under ordinary object dispatch. Neither result narrowed.
Expression counts (0,0,2,0) stayed unchanged with an unknown caller.
These are lexical candidates only. Applying the condition to executions
requires complete caller coverage, correct binding and field summaries,
and preservation of both parameter values until the reads.

Next, which labels must the unresolved field writes exclude to rule
out the nil fallback? Compare closed writer coverage, an uninitialized
read and a write from an unlisted producer.

## Does the field still hold the value checked in the guard?

Run with the previous four private roots.

```sh
ruby -Ilib "$b/paired.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib "$b/field_paths.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Six reads across two lexical fields supplied three left and three
right arguments. Across the fields, nine graph inputs referenced
method results. Four stopped at receivers, four at external constructors,
four at external calls and one at a complex store. At each read the
same method has a direct assignment on the left of the first guard.
Three assignments call a visible lexical definition. Three do not.

The synthetic shape below shows the path condition.

```ruby
return if !(@item = lookup) || @item.invalid?
price(a: @item)
```

The assignment runs before the read on every normal fallthrough.
Under ordinary negation, fallthrough implies a truthy assigned value.
An initial nil before this assignment cannot reach the later read by
itself. A direct conditional assignment need not have this property.
Three reads had additional intervening statements. Even the adjacent
cases have the second predicate call. Syntactic uniqueness of the
assignment cannot establish absence of hidden writes.

Assume stable storage, ordinary negation and self truthiness, complete
caller coverage and correct binding. With paired arguments the seven
calls now exclude both nil and false from the OR result. Independent
propagation still admits nil by pairing defaults from different calls.
This is a conditional truthiness invariant. Several classes remain.
Across both OR positions (a,b,c,d) = (0,0,2,0) before and after this
constraint and after admitting an unknown caller. Allowing nil at
any one of the six reads in turn restores nil in all six trials.

### Exact condition on a write followed by a read

Let R contain pairs of assigned and later observed labels. Restrict
to truthy first components and project the second to obtain S.
For the Shop control with either (s,nil) or (nil,s) for every s in S,
the results are S plus nil if false belongs to S. A nonempty S yields
an extra exactly when it is a singleton truthy label. A singleton nil
is already forward fixed and false alone admits both false and nil.

Enumerate 65,536 relations on nil, false, Integer and String.
Counts (a,b,c,d) = (768,1536,62976,256 empty). Each empty case lacks
a surviving assignment. Every extra survives widening the skipped
operand and loses fixation when a post-check nil is admitted. A minimal
counterexample adds (Integer,nil) to (Integer,Integer). An unlisted
writer can supply that second pair. No runtime type is established.

Next, inspect the interval from the guard assignment to the field read.
Separate visible writes, calls with a visible body and unresolved
effects. Does any path retain the truthiness result without assuming
that every intervening call preserves the field?

## Which effects remain between the check and the field read?

Use the same four private roots.

```sh
ruby -Ilib "$b/field_effects.rb" "$root1" "$root2" "$root3" "$root4"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Assume ordinary negation. Start on the right of the first OR after
assignment. Count only predicates of intervening if statements whose
taken arms end in return. For the final call include earlier receiver
and argument expressions. The invocation consuming the field comes
after the read. Count syntax occurrences, including nested calls that
might be skipped. No explicit second write to the field passed the
initial gate filter.

Each of six first guards sends to the field. Each name matched two
lexical instance definitions. None of the twelve candidate occurrences
showed a direct write of the same field name, but all contained calls.
This gives no dispatch, alias or callback guarantee. Three intervals
also include five later guards. Dropping their return arms leaves 13
calls in the predicates. Eight have unresolved receivers, four have
no lexical destination body and one sends to the field. The final
prefixes contain six constant reads and six symbols. Constant lookup
can involve loading or missing-constant handling.

| Assumed to preserve truthiness | Reads retained | OR positions excluding nil |
|---|---:|---:|
| No opaque effects | 0 | 0 |
| Final prefix | 0 | 0 |
| Prefix and first guard | 3 | 0 |
| Prefix and all guards | 6 | 1 |

The first row grants no preservation premise to opaque operations.
The checks deliberately leave an unmodeled phase free. Across all
four comparisons the exact type counts are (a,b,c,d) = (0,0,2,0).
These are sufficient premises for the tested abstraction. A later
write can restore truthiness even if an earlier predicate clears it.

### Can a guard safely change the field?

Let a guard row contain its stop flag and post-state. Join rows with
stop false to a relation from that state to the later read. The read
is fixed at T iff this join is nonempty and every surviving read is T.
For truthiness alone, require the final labels to exclude nil and
false. A write on a stopping path imposes no condition. For example,
a stopping predicate may set nil while a continuing one sets Integer.
An identity suffix preserves Integer. Permitting the continuing
transition to end at nil introduces an alternative.

Exhaust 64 guard relations and 512 suffix relations over nil, Integer
and String. With the forward baseline forgetting the stop flag, counts
are (3048,3456,20432,5832 empty). All 3456 extras survive a fresh
stopping state and lose fixation when a reachable suffix admits a
fresh output. Filtering the flag before forward propagation matches
the complete join in every case, giving (6504,0,20432,5832 empty).
The gap here is entirely due to dropping the stop flag.

Next, test whether two later checks of the same state produce a
correlation missed even after filtering each stop flag. Compare a
preserved snapshot with a reread after an unknown callback.

## Can two checks still hide a fixed result after stop filtering?

Run on the same private roots. This is a synthetic model and a separate
static inventory of possible sites.

```sh
ruby -Ilib "$b/rechecks_test.rb"
ruby -Ilib "$b/rechecks.rb" "$root1" "$root2" "$root3" "$root4"
```

Remove stopping rows first. Let F(x,t) and G(y,t) describe surviving
checks on one stable result label t, before and after a callback with
transition E(x,y). Each state has two values. Locally filter every
table in both directions until each remaining value has support in
every incident table. Compare the surviving type domain with complete
triples. Count the one result position per experiment.

For a label t form the rectangle of inputs allowed by F for t crossed
with outputs allowed by G for t. The label occurs exactly when E
intersects its rectangle. Each point in the intersection witnesses a
complete triple and every triple supplies such a point. Thus an extra
requires two locally supported labels and exactly one intersected
rectangle. Adding one transition destroys fixation exactly when the
new point belongs to the excluded rectangle.

### Both states can vary

In Shop let String pass either check in both states. Let Integer pass
the first check only in state zero and the second only in state one.
Allow all transitions except (0,1). Every label and state has local
support. The three complete triples all give String. Either state can
change across solutions. Adding (0,1) admits Integer. So does allowing
Integer at state one in the first check or zero in the second.

| Transition family | a Local | b Extra | c Alternative | d Empty | Cut |
|---|---:|---:|---:|---:|---:|
| All 4096 table triples | 1698 | 56 | 643 | 1699 | 0 |
| Identity only, subset | 114 | 12 | 49 | 81 | 0 |
| Unrestricted reread, subset | 126 | 0 | 81 | 49 | 0 |

All 56 extras survived adding a fresh label to the first check alone.
Each lost fixation when every transition was admitted. Twenty-four
had two transition rows and could admit one more without loss.
The other 32 had three rows and the only missing transition supplied
the excluded label. Every single-edge extension agreed with the test
above. For a known stable snapshot, identifying x with y and intersecting
F and G directly recovers all 12 identity extras by forward filtering.
An unrestricted reread instead makes independent supports composable.

### Static boundary

Of the six intervals, three read the same field in a later predicate.
Two pass it as an argument after a separate intervening test. One
sends a different message to the field. No repeated predicate text
or shared local input was found between tests. Lexical reads do not
establish a preserved snapshot, the two guard relations or a missing
transition. Retaining unknown effects gives (0,0,2,0) for the previous
two OR positions. The 56 synthetic extras do not count as application
types. Stopping paths must be handled separately for a whole-method
claim.

Next, allow the result label itself to change during the callback.
Can a summary that preserves the state transition and both separate
label sets still miss a fixed post-call type? Compare with the full
joint transition and widen one omitted outcome at a time.

## What if a callback can change the type as well as the state?

Use a synthetic binary state and two labels coded 0 (String) and
1 (Integer). A transition row (x,t,y,u) records the state and label
before and after the call. For this experiment fix the two surviving
guards at x = t and y = u. Count one post-call label per relation.

```sh
ruby "$b/changing_labels.rb"
ruby -Ilib -e 'ARGV.each { |f| require_relative f }' "$b"/*_test.rb
```

Filter unary domains on both guards and the complete transition table
until stable. Independently enumerate all combinations of surviving
pre and post pairs. A label u is possible exactly when some row
(x,x,u,u) exists. For each extra, test every omitted transition singly.
A new row destroys fixation exactly when it passes both guards and
ends with the excluded label.

| Family | a Unary closure | b Extra | c Alternative | d Empty | Cut |
|---|---:|---:|---:|---:|---:|
| All binary relations | 1016 | 23560 | 36864 | 4096 | 0 |
| Total functions, subset | 46 | 114 | 32 | 64 | 0 |

Of the 23,560 extras, 15,752 admit a surviving change of type.
Across the extras, 154,000 single-row extensions preserve fixation
and 47,120 destroy it. Each extra has two destructive extensions,
one per pre-state. Forward propagation that retains each entire input
pair, looks up its reachable output pairs, then filters the second
guard matches all answers (24576,0,36864,4096). Unary closure loses
the joint support needed by the two guards.

### How much information is missing from separate tables?

Rejoin the transition projections before checking either guard.
Storing state transitions and the two individual label sets admits
a spurious alternative for every extra and 184 forward singletons.
Storing all six two-column projections still loses 15,168 extras.
Even all four three-column projections lose 2,688.

A smallest example has rows 0111, 1011, 1101, 1110 and 1100.
Only 1100 survives. Adding 1111 admits Integer without changing
any three-column projection. Each of the first four rows covers a
different projection of 1111. Any missing binary row reconstructed
from all triples needs its four one-coordinate neighbors. If it
would pass both guards, every such neighbor fails one guard, so
another row is needed for a nonempty original answer. Exhaustion
through four rows confirms the lower bound.

For a deterministic callback, storing (x,t,y) and (x,t,u) suffices.
Their common input uniquely determines both outputs. All 256 total
functions passed this check. Even in this subset all pair projections
lose 26 fixed results. These counts concern the finite model only.
Ordinary deterministic code need not be deterministic on two abstract
input labels. Hidden object state can distinguish executions.

Next, test how much weaker than determinism the condition can be.
Compare independently recombined output pairs per input with the
feasible pairs after the second guard. Can a nonrectangular relation
still preserve every possible post-call type for this guard?

## Which guards tolerate separate output summaries?

Use the two surviving input pairs from the preceding experiment.
Each has one set of possible (state, type) outputs. There are 16
sets per input, giving 256 distinct experiments after ignoring the
two rejected inputs. Each represents 256 of the previous relations.

```sh
ruby "$b/guard_projection.rb"
ruby "$b/guard_projection_test.rb"
```

For each input i let R_i be its output pairs and B_i the Cartesian
product of its state and type projections. Write L(G,R) for the types
of rows in R accepted by guard G. The separate forward summary uses
the union of L(G,B_i). The exact result uses the union of L(G,R_i).
This baseline keeps each input pair intact.

For the diagonal guard, (a,b,c,d) = (54,42,144,16 empty). The summary
also invents surviving outcomes in seven empty cases. Thus 207 answers
are exact. Check every omitted output pair for each extra. Of 160
single-row additions, 76 preserve the answer and 84 destroy it.
An addition destroys fixation exactly when the guard accepts its row
with the other type.

| Required agreement | Exact out of 256 |
|---|---:|
| Fixed guard, both inputs together | 207 |
| Fixed guard, any subset of inputs | 169 |
| Any guard, both inputs together | 158 |
| Any guard, any subset of inputs | 100 |

For a fixed guard, every label admitted by a box must have some real
accepted witness, possibly at another input. For arbitrary input
subsets, apply this condition per input by selecting one input alone.
For arbitrary guards, the union of boxes must equal the union of
relations because a guard can isolate any missing pair. Requiring
both freedoms forces R_i = B_i for every input. This allows multiple
outputs, so determinism is sufficient but unnecessary.

### What can be certified from the summary alone?

The 256 experiments yield 100 distinct pairs of boxes. Nineteen allow
different answers with the same summary. Seven even admit opposite
singletons. For example, take one active input and output pairs 01
and 10. Adding 00 fixes the diagonal result at String. Adding 11
instead fixes it at Integer. Both have the same full box. No procedure
using only those projections can distinguish them.

For any proposed result set S, delete from each box every guard-passing
row whose label is outside S. The set S is realizable exactly when
each remainder still has the original state and type projections and
their combined guard-passing labels equal S. Necessity follows because
any realizing relation must be contained in the remainders. For
sufficiency take the remainders themselves. This also handles S empty.

A label is individually forced if some input containing it accepts
that label at every available state, or that input has only that label
and some accepted state. Otherwise its accepted pairs can all be
deleted without losing a projection. Individual necessity does not
settle emptiness. A guard accepting every label at state zero and
none at state one forces a nonempty result from a full box without
forcing a particular label.

Checked against enumeration for every guard on two binary input
boxes and on a single two-state, three-label box. These are synthetic
finite results. Missing application dispatch and effect information
remain open.

Next, test sequential guards. If two checks each preserve the exact
type set in isolation, does their conjunction still do so? Find a
minimal counterexample and a condition for reusing a summary.

## Can individually exact guards share a summary?

Keep the post-call state and label unchanged between pure tests. Use
the preceding union of real rows R and the union B of Cartesian
products of state and label candidates per input. Only consider ordered
guard pairs for which each guard alone returns exactly the same labels
on R and B. Include repetitions. Apply both guards to the same row.

```sh
ruby "$b/guard_sequences.rb"
ruby "$b/guard_sequences_test.rb"
```

| States and inputs | a Projected | b Extra | c Alternative | d Empty | Empty masked by projection |
|---|---:|---:|---:|---:|---:|
| Two states, two inputs | 24506 | 0 | 7569 | 21603 | 0 |
| Three states, one input | 74822 | 1308 | 28561 | 71017 | 912 |

There were no cutoffs. Counts refer to synthetic table and guard
combinations. The last column is included in the empty count. Simply
intersecting the two separately returned type sets lost precision in
7,716 and 25,680 combinations respectively, even when a common row
could be checked using B.

### A sharp boundary

For two states, consider a label accepted by a common summary row.
If that row is real, the label has a witness. Otherwise each individual
guard must have a real witness for this label at the only other state.
They therefore share a witness. The argument works for arbitrarily
many individually exact tests with two states.

Three rows suffice to defeat this argument. Take String at states 0
and 1 and Integer at state 2. The first test excludes (0,String)
and the second excludes (1,String). Individually both labels survive.
Together only Integer survives, yet the product admits (2,String).
At least two real rows of the excluded label are needed to witness
the separate tests, plus one row for the fixed label. Of the 1,308
extras, 192 have three rows, 672 four and 444 five. Testing every
missing row individually preserved fixation in 1,056 extensions and
destroyed it in 1,308. The destructive row must pass both tests with
the excluded label. Every extra has exactly one such extension.

### Exact reuse for a finite family

For each row record the set of tests it passes. The summary is exact
for every positive conjunction iff each summary row has a real row
of the same label passing at least all those tests. Necessity follows
by asking for precisely the summary row's tests. Sufficiency follows
by using its covering real row for any subset. Include the empty
conjunction and assume R is contained in B. Keeping only inclusion-maximal
test sets per label preserves all such answers. Negated tests must be
included explicitly if needed.

For n tests, place String at n different states and Integer at one
more. Test i excludes just String at state i. Every proper subfamily
is exact but the full conjunction loses fixation. Checked n from two
through six. The maximal-set summary also matched direct enumeration
on 64 three-state relations and all eight subsets of a fixed test family.

No such stability assumption was established for the application
callbacks. Next, let a transition intervene between tests. Compare
an identity transition with a state update that preserves labels,
and determine what information about the successor must be retained.

### Moving the second guard across a state update

Run `ruby verification/experiments/keystone_backbone/guard_updates.rb`.
One synthetic input, binary states and labels, all 16 relations and
ordered guard pairs from 16 tables, nine total label-preserving state
relations including nondeterministic updates. Compare real paths with
paths from the rectangular forward summary using the same update.
Require both guards separately to preserve the label set, either
checking both before the update (stale) or each at its own time.
The combined query always checks the second guard after the update.

| filter | a | b | c | d empty | masked empty | b if intersecting separate exact label sets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| identity control | 1162 | 0 | 225 | 1911 | 0 | 60 |
| stale | 10954 | 84 | 2019 | 16625 | 114 | 224 |
| timed | 11826 | 0 | 2579 | 16831 | 0 | 264 |

No cutoffs. Filters select different populations. Take (0,String)
and (1,Integer), swap states, allow everything first and reject only
(1,String) second. Both checks pass separately before the swap.
Only Integer survives the actual sequence. Across all stale b cases
adding one missing edge at a time preserved 36 and destroyed 84.
Loss requires and suffices that the excluded type occurs at the new
source passing the first guard and passes the second at the destination.

For a shared update, pull the second predicate back to starting rows
by existentially testing successors. The previous two-state proof
applies directly. Retaining only the two label sets loses the shared
start even with identity. For input-dependent updates the proof can
fail. Input one has the two rows above and always sets state 1.
Input two has only (1,String) and sets state 0. Reject (0,String)
at each time. Both individual tests preserve both labels globally.
The invented (1,String) at input one survives both, while each real
String fails once. Integer alone is fixed.

For each label view paths as edges from start to end, with real
edges contained in summary edges. For every summary edge, keep each
endpoint occurring on its respective side in the real graph. Replace
any missing endpoint by every real endpoint on that side. All
individually exact pre/post tests compose exactly iff every resulting
pair is real. Empty real graphs impose no condition.

Indeed, if a summary edge passes both tests, individual exactness
supplies a passing real endpoint on each missing side. The condition
joins these witnesses. Conversely, given a missing resulting pair,
accept on each side just the original and chosen endpoint for this
label. Each side has a real witness but the only possible real pair
is missing. Accept all other labels freely. With one other surviving
label this is b, with none it is a masked contradiction. Checked
against all 81 nested binary graphs and 16 subset test pairs each.

These are finite synthetic results. Next, find the largest safe
summary for three successive tests and check whether pairwise path
information suffices when the update depends on hidden input.
### Three observations and a hidden input

Run `ruby verification/experiments/keystone_backbone/path_triples.rb`.
For String and Integer independently choose any subset of the eight
binary triples. Require the same target triple for either label.
This gives 256 squared times eight synthetic queries. Compare exact
path membership with joining adjacent projections or all three pair
projections per label before testing membership. The counts combine
the independent label choices by multiplication for each target.
These baselines discard hidden input identity. They do not establish
a gap against propagation retaining that identity.

| projections | a | b | c | d empty | masked empty | changed tables / 256 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| adjacent | 196608 | 65536 | 131072 | 131072 | 57344 | 156 |
| all pairs | 229376 | 32768 | 131072 | 131072 | 30720 | 90 |

No cutoff. For every b add each absent path of the excluded label
separately. Only adding the target destroys fixation. Adjacent retained
163840 and lost 65536, all pairs retained 65536 and lost 32768.

Request 000. Integer has 000. String has 001, 100 and 010. Each pair
has support for 00, yet no String path passes. Adding 000 to String
leaves all pair tables identical while changing the answer. This also
rules out any decision procedure using those tables alone. Three
String rows are minimal since any two distinct pairs of positions
cover the whole triple and cannot share a witness for an absent
target. Adjacent pairs alone need only the first two String rows.

A shared state-only chain admits arbitrary recombination at a common
middle state, so adjacent joins are exact. Conversely every binary
triple relation is a union of at most two such chains, by retaining
the initial bit as context through the second update. Within each
context the first bit is constant so adjacent joins reconstruct it.
Thus two contexts suffice for the failure and one cannot produce it
under these chain assumptions. The experiment permits partial updates.

For any number of binary times at least two, pair reconstruction is
exact for all singleton queries iff the relation is closed under
coordinatewise majority of three paths. Necessity follows since any
two coordinates of the majority agree together with some voter.
For sufficiency take a pair-supported target. Induct on the size of
the subset of coordinates to match. Pairs have witnesses. For larger
subsets omit each of three distinct positions in turn and obtain
three witnesses by induction. Their majority matches every required
position. At three times just one round of majorities therefore gives
the entire pair join. Verified this equality and the two-context
construction on all 256 tables. Exact reconstruction also suffices
for arbitrary per-time guards by taking unions of singleton queries.

Next, with the same original hidden-input constraints retained, compare
local support propagation and exact solutions. Determine when a
majority witness actually survives that stronger baseline.

### Retaining the same hidden input in both constraints

Run `ruby verification/experiments/keystone_backbone/context_support.rb`.
Fix the three observed states first. Allow an independent binary hidden
input H and a constant type T. Each of the two transitions then accepts
a subset of the four (T,H) pairs. All 256 ordered table pairs are
realizable by allowing precisely these transitions on the requested
states. Count once per residual problem. This is a different population
from the path experiment. Local propagation keeps both original tables,
repeatedly removing values lacking support in either table. Exact
solutions are the intersection of the same tables.

Found (a,b,c,d empty) = (114,12,49,81), two masked contradictions,
no cutoff. Take left {String0,Integer1} and right
{String1,Integer0,Integer1}. Neither domain shrinks, yet Integer1
alone survives. Adding one missing entry at a time across b retained
eight and lost 24. Loss occurs exactly when adding the excluded type
with an input supported for it on the opposite side.

Necessary and sufficient for b here is that both tables project onto
both full domains and the intersection has exactly one type. Full
projections prevent any removal. Otherwise a binary domain becomes
singleton or empty. Once singleton, support in each table for a value
of the other variable requires the identical pair, making the fixed
point exact. This argument also separates the two disjoint full
matching tables that mask contradictions. It assumes an independent
hidden input. If H is forced by the first observed bit, no gap remains.

Next, test three transitions sharing the same input and type. Does
checking every pair of transition tables suffice, and how does input
domain size bound the number needed?

### How many shared-input constraints must be checked together?

Run `ruby verification/experiments/keystone_backbone/shared_width.rb`.
Use three ordered tables over the same two variables, a binary type
and an input with n values. For each k-subset intersect its tables,
then propagate individual type and input domains through all such
intersections to a fixed point. Compare with the full intersection.
All tables remain in the problem. Width k measures how many constraints
a local check sees, not the cost of computing the exact solution.

| n | k | a | b | c | d empty | masked empty | kept | lost |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 1 | 1326 | 144 | 225 | 2401 | 48 | 120 | 228 |
| 2 | 2 | 1470 | 0 | 225 | 2401 | 0 | 0 | 0 |
| 3 | 1 | 93158 | 22776 | 28561 | 117649 | 6468 | 52092 | 44226 |
| 3 | 2 | 115922 | 12 | 28561 | 117649 | 0 | 0 | 36 |

No cutoffs. Kept and lost count adding each missing entry of the
excluded type separately across b. An input missing from exactly one
table supplies a new solution upon that addition. Any other single
addition leaves at least one blocker for that input.

For m tables, any globally excluded type has a certificate of at most
min(n,m) tables. Choose one rejecting table for each input. Their
intersection rules out the type. This bound is tight even with input
feedback. Partition the inputs into min(n,m) nonempty groups. Each
table forbids String in one distinct group and always permits Integer.
Pad with universal tables. Every smaller block admits String somewhere
and Integer everywhere. Verified the singleton-group construction for
n=m from two through ten at every width. Directly intersecting input
bit sets per type avoids enumerating blocks when only the answer matters.

A sharper criterion holds at k >= 2 for binary types. An input without
a solution has one rejecting table per type, so at most two tables
remove it. All supported inputs survive. Thus when Integer alone is
possible, restrict String supports to the globally valid inputs. A
miss occurs iff every k tables share some restricted String input.
Indeed the restricted domain and both types then form a fixed point.
For n=m=3 and k=2 each input must be valid and each table must reject
a distinct single String input. The 12 cases are six permutations
times two choices of surviving type.

If the excluded type's supports are intervals in one common input
order, two checks together suffice regardless of n. Either one set
is empty or the largest lower endpoint exceeds the smallest upper
endpoint, giving a disjoint pair. Tested triples of intervals over
five inputs with every nonempty survivor subset. This is a synthetic
condition, not an assumption about application callbacks.

Next, can the interval guarantee be recognized when no input order
is supplied? Compare existence of a common order with the weaker
condition that every subfamily with empty intersection has a disjoint
pair, including after candidate widening.

### Pair checks under input restriction and support widening

Run `ruby verification/experiments/keystone_backbone/support_families.rb`.
Take four distinct unordered String support sets over four inputs,
including the possibility of an empty set. Integer accepts the whole
current nonempty domain D. Check every subfamily for the Helly property
here meaning that a nonempty family with empty intersection has an
empty member or a disjoint pair. Call this robust if it holds on
restriction to every D.

Of 1820 families, 1490 admit a common interval order and 51 more
are robust. Another 36 pass only before some restriction and 243
already fail on the full domain. For example {01,02,03,0123} is
robust but 0 cannot be adjacent to three inputs. Digits denote set
members. In {012,013,023,0123} all sets contain 0, yet removing 0
leaves a triangle among the first three. Integer alone survives
though every pair still admits String.

For all subfamilies and all restrictions, pair checks suffice iff
there are no three rows and three inputs whose membership matrix
has zeros on the diagonal and ones everywhere else, up to ordering.
Such a triangle directly gives a miss. Conversely take a minimal
empty intersection after restriction with at least three rows. For
each row choose an input surviving all the others. It must be missing
from that row. These witnesses are distinct and any three give the
matrix. This is the hereditary Helly condition. A triangle need not
cause a miss with every row present since another row may block it.

Using all four rows on each of 15 domains gave (a,b,c,d) =
(24881,203,2216,0) with no cutoffs. Integer always has a witness.
Checked the pair criterion against the previous fixed-point propagator.
For each b add each missing String entry in the original universe,
including inactive inputs. Fixation survived 612 and disappeared
524 times. Separately, 1272 single-entry edits to robust families
created a triangle, counting edits rather than distinct families.

The minimum additions needed to break robustness are obtained by
choosing three rows and three distinct inputs missing respectively
from those rows. Count the missing off-diagonal entries and minimize.
Every future triangle requires its diagonal to be absent already,
and filling just those off-diagonal holes suffices. With no such
assignment robustness survives arbitrary additions. Distances 0
through 4 occurred 279, 789, 584, 144 and 18 times, with six
unreachable. Checked against shortest single-entry edit sequences
on all 3876 four-row multisets including duplicates.

Next, distinguish breaking robustness from breaking a specific fixed
query. Find the cheapest edits making every pair admit String while
the whole family still excludes it, without dropping any constraints.

### Minimum widening without changing the query

Run `ruby verification/experiments/keystone_backbone/fixed_widening.rb`.
Keep every row and the full input domain. Integer always accepts
every input. Add individual String entries while preserving at least
one rejection in every input column. A width k miss means every
k-row intersection is nonempty although the full intersection is
empty. This exactly models the earlier block propagation since
Integer keeps every input alive.

For an initially excluded String, such a widening exists iff the
missing entries contain a matching of size k+1 between rows and
inputs. Necessity follows by taking a minimal subfamily with empty
intersection after editing. It has at least k+1 rows. Omitting each
row yields a distinct witness input rejected by that row, hence an
originally missing entry. Conversely, in each matched column fill
all entries except its matched hole. Leave other columns alone.
Any k rows avoid at least one matched row and share its column.
Thus the maximum matching size is the smallest check width guaranteed
to detect exclusion after every widening preserving fixation.

To minimize cost, process one column at a time. Choose any proper
superset of its support or keep it unchanged, always excluding the
full row set. Charge the number of additions. Record the cheapest
cost per union of witnessed k-row subsets. Future column choices
depend only on which subsets remain uncovered. The final full
coverage cost is exact. This enumeration is exponential in the number
of blocks. Checked it and matching feasibility independently against
single-entry edit paths for both k=2 and k=3 on all 3876 four-row
multisets over four inputs.

On 1820 distinct four-row families at k=2, (a,b,c,d) =
(1455,91,274,0) before edits, no cutoff. Of the 1546 fixed cases
the minimum costs 0 through 5 occurred 91, 414, 585, 349, 96 and
11 times respectively. No fixed case here was unreachable. With
duplicates, two empty rows and two universal rows cannot be widened
to a miss because a witness for the two empty rows would satisfy all.
For the 91 existing misses, single additions kept 292 and lost 236.

The fixed-query cost exceeded the earlier triangle distance in 838
families by up to two entries. Take the empty set and {01,02,12}
where digits are input names. A triangle exists already. The empty
row needs two additions to intersect all three others, and adding
0 and 1 there suffices. No single edit to another row helps.

Next, relax the universal Integer assumption. Determine whether
matching on surviving inputs alone is sufficient when local checks
can prune inputs, then test a third type where input pruning itself
may fail.

### When invalid inputs keep impossible types alive

Run `ruby verification/experiments/keystone_backbone/type_feedback.rb`.
First suppose only one type survives globally and width k is at
least the number of types. For any invalid input choose one rejecting
table per type and pad to k tables. This block removes the input.
Every valid input remains supported by the surviving type. Thus
when widening only an excluded type while keeping it excluded, the
previous matching and minimum cost results for that type apply on
the valid columns alone. Edits elsewhere cannot help. For binary
types the test compares this reduction with unrestricted edit paths
on three String rows over four inputs and every nonempty Integer
support. The reduction assumes that valid inputs stay fixed.

For a separate controlled experiment take three tables, three inputs
and two or three types. A cell (type,input) is either universal or
rejected by exactly one named table. Enumerate all four choices per
cell. Propagate both domains over all table pairs to convergence.
The restriction on rejection counts makes these populations different
from the earlier unrestricted binary enumeration.

| types | a | b | c | d empty | masked empty | b with invalid input | kept | lost |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 1986 | 12 | 1369 | 729 | 0 | 0 | 0 | 36 |
| 3 | 79677 | 1242 | 161542 | 19683 | 12 | 378 | 540 | 7452 |

No cutoffs. For each b, filling a single missing entry creates a
global witness for its type, so fixation survives exactly for edits
to the already surviving type.

In this model a row or column lacking a universal cell must contain
all three rejection names among remaining cells to survive. Each
pair omits just one name. Thus with one globally surviving type and
some invalid input, a miss requires all three inputs to support an
excluded type locally and all three types to support the invalid
input locally. These conditions together are sufficient. Both
excluded rows must be permutations, and every invalid column must
be a permutation. There are three choices of survivor and six
orders for the first excluded row. For one invalid column choose
its position and any of four second permutations disagreeing there.
For two invalid columns choose their positions and any of three
permutations disagreeing at both. The survivor's cells are forced.
This gives 3 times 6 times (12 + 9) = 378.

For arbitrary width k >= 2 take k+1 tables, types and inputs numbered
from zero. Reject each cell only in table (type + input) modulo
(k+1), except (0,0) which is universal. All domains remain full by
cyclic symmetry and the sole solution is (0,0). Restricting to real
inputs beforehand would erase the miss. Removing the last type
restores exact propagation. Checked k from two through seven. This
attains the minimum number of types needed to retain an invalid
input and the minimum inputs needed to retain an impossible type.

Next, allow multiple rejections per cell. Can a smaller set of local
witnesses certify feedback without running every block, and which
single edits remove feedback while leaving the type fixed?

### Arbitrary rejection sets and edits preserving all solutions

Run `ruby verification/experiments/keystone_backbone/rejection_sets.rb`.
Three types by three inputs, with each cell independently rejected
by any subset of m tables. Empty rejection sets are exact solutions.
Use width two. On a line (row or column) without a solution, all
three cells are needed for local survival. A pair of tables can
reject any two cells. It can reject all three iff two rejection
sets overlap, by choosing a common table and one rejecting the
remaining cell. Thus pairwise disjointness of three nonempty sets
certifies local support without iterating table pairs.

With one real type, if all inputs are valid, b requires and suffices
that some other row has three disjoint rejection sets. Otherwise b
requires all inputs to survive, hence all types to support each
invalid input. Both excluded rows and every invalid column must
have disjoint rejection sets within each line. Conversely those
tests preserve the entire matrix. Call the latter case feedback.

| m | a | b | c | d empty | feedback | feedback with multiple rejection |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 3 | 59635425 | 12618 | 34216078 | 40353607 | 378 | 0 |
| 4 | 24636584295 | 1337580 | 5638195486 | 38443359375 | 133380 | 113508 |

No cutoffs. Count by row independence for c and d. Each excluded
row has (2^m - 1)^3 choices. Enumerate b by the line tests above,
fixing the survivor first and multiplying by three. Subtract from
all single-type matrices for a. For m=3 disjoint nonempty triples
use only singletons, explaining the unchanged 378 from the control.
For each b remove one rejection at a time. Only removing the last
rejection of an excluded type cell loses fixation. Kept/lost counts
were 48168/54540 and 8759664/4513536 respectively.

Now add one rejection to an already rejected cell in feedback cases.
This preserves every solution. The miss disappears iff the new
table already rejects another cell in an incident line without a
solution. Such overlap kills that line, and losing any necessary
row or column breaks feedback. With an invalid input still present
no other kind of miss is possible. For m=3 all 5616 edits resolved
the miss. For m=4, 2488320 resolved it and 371520 preserved it.
For example start with the previous three-table cyclic example and
an unrestricted fourth table. Adding only that fourth table to any
nonempty cell creates no overlap. Tests compare every possible
nonempty-set triple against explicit pair checks, and propagate
each eligible edit on all m=3 feedback representatives and every
101st m=4 representative. Counts use the full enumeration by symmetry.

Next, increase the number of inputs to four. A row may now lose a
cell and still pass. Determine when a single edit starts a cascade
that reaches the fixed type, and when redundant witnesses stop it.

### Four inputs and the loss of a supporting column

Run `ruby verification/experiments/keystone_backbone/input_cascade.rb`.
Return to the three-table control with at most one rejection per
cell before editing. Use three types and four ordered inputs. The
single edit may add a second rejection. Each cell stores the set
of table pairs it passes. Bits 1, 2 and 4 name pairs by the omitted
table. A universal cell is 7, and two rejections give 0.

A decision rule works for any number of inputs and tables, width k
and exactly k+1 types, assuming one globally valid type. Let V be
the valid inputs. Let P contain all inputs passing every block with
some type, possibly a different type per block. It contains V.

* If P contains invalid inputs and every type passes every block
  somewhere on P, all types and P form the greatest fixed point.
* Otherwise only V can survive. Indeed, if P differs from V and a
  type fails on P, removing it leaves at most k types. Each invalid
  input can then be rejected by one block, choosing a rejecting
  table for each remaining type. On V, retain exactly those types
  passing each block somewhere on V. The real type sustains all V.

This separates a miss with invalid inputs (feedback) from one using
only valid inputs (direct). A direct miss can coexist with support
from invalid inputs before an edit. The classification uses the
final input domain.

For the full control population (a,b,c,d empty) =
(3287601,156924,12801250,531441), no cutoffs. Count d as 3^12
and c by subtraction from 4^12. Enumerate the single-type cases
up to input permutations and survivor position, restoring their
multiplicities. Of b, 57780 have feedback and 99144 are direct.
Removing one rejection across b kept 209304 and lost 1255392.

Across feedback cases add a rejection to an already rejected cell.
The two possible additions have identical pair support. All exact
solutions are unchanged. Propagation found the fixed type in 732672
edits, retained feedback in 361584, and switched to a direct miss
in 77760. Checked against iterative propagation for every original
single-type representative and every distinct edited support matrix
per feedback representative.

Example columns in type order A,B,C are (1,2,4), (7,1,1),
(7,1,2), (7,4,4). Only A is real. Changing one entry to 0 gives
three outcomes. Removing B's support in column two leaves a duplicate
in column three, so feedback persists. Removing A's support in column
one kills that column but C still has all three bits on valid inputs.
Removing C's support in column two eliminates C, then column one,
then B, leaving A alone.

Next, with k+2 types the first lost type need not eliminate every
invalid input. Characterize the smallest remaining set of types
that can sustain an invalid input and test whether different such
sets can coexist without sharing an impossible type.

### How many impossible types are necessary?

Run `ruby verification/experiments/keystone_backbone/type_cores.rb`.
Keep three tables, width two, three inputs, one exact solution at
(0,0) and exactly one rejecting table everywhere else. A core here
is an inclusion-minimal subset of impossible types that, together
with type zero, retains an invalid input after propagation. Bits
1, 2, 4 again denote the supported table pair and 7 supports all.

Every surviving impossible row needs all three bits across three
columns and thus is a permutation. It needs both invalid columns.
Conversely a set of permutation rows sustains itself iff together
with row zero it covers all bits in each invalid column. This is
a set cover of four missing (column,bit) requirements. At most four
rows are needed since each minimal member owns a private requirement.
For example 711, 214, 241, 412, 421 needs all four impossible
rows. The two invalid columns each need bits 2 and 4 separately.

| types | a | b | minimum 2 | minimum 3 | minimum 4 | disjoint cores |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 4 | 175599 | 1548 | 1404 | 144 | 0 | 0 |
| 5 | 4695903 | 87066 | 73026 | 13968 | 72 | 54 |

By construction c and d are zero, no cutoff. Counts restore ordered
row multiplicities and weight each nonpermutation by 21. Checked
all subsets of the compressed five-type representatives against
iterative propagation. Removing a single rejection across b kept
3096 and lost 13932 for four types, kept 174132 and lost 1044792
for five. Only changes in row zero preserve fixation.

With five types, 432 cases contain minimal sets of different sizes.
In 54 cases two sets share no impossible type. For example take
711 and two copies each of 124 and 142. Choosing one of each
permutation suffices. These are distinct type identities with
duplicate behavior. Both sets still share the invalid inputs.
Eliminating feedback by deleting impossible types requires hitting
every minimal set, so deleting one arbitrary member of one set can
fail.

There is no constant bound when inputs also grow. Add n impossible
types and n invalid inputs indexed modulo n to the unique solution.
Fill every other cell with bit 1 except that impossible row i gets
bit 2 at invalid input i+1 and bit 4 at i+2. Each row and column
initially passes all checks. Removing row i removes the sole bit 2
at i+1, eliminating that column. Row i-1 then loses its sole bit 4.
Repeating around the cycle removes every impossible type. Monotonicity
rules out all smaller subsets. Tested n from three through twelve
including every single row deletion. This needs just one rejecting
table per nonsolution cell.

Next, bound the largest minimal set as a function of input count
in this model. Can the four-requirement example be extended to
two private requirements per invalid column while still forcing
every such column to remain necessary?

### Sharp bounds up to seven invalid inputs

Run `ruby verification/experiments/keystone_backbone/core_bound.rb`.
In the same three-table model use one true cell and n invalid inputs.
All other cells have exactly one rejection. Count impossible types
in an inclusion-minimal type set retaining an invalid input.

At the fixed point every selected impossible type must remain.
Otherwise dropping it preserves that fixed point. Each must be the
sole provider of some bit at a surviving invalid column. If not,
deleting it leaves every remaining row and column supported. Since
the true type already supplies one bit (the base) per invalid column,
there are at most 2n such types.

Equality forces all n columns to survive and each to have two
distinct private providers, all 2n providers different. Every other
entry in that column must be its base. If three columns have the
same base, remove one of those columns and both its providers.
Every remaining row still sees that base in at least one of the
other two columns since it differs from the base in only one invalid
column. The remaining columns keep their providers. This contradicts
minimality. Three possible bases therefore force n <= 6 at equality.
For n >= 7 the upper bound improves to 2n - 1.

For each ordered base sequence construct both providers per column
by replacing just that entry. In the valid column give each provider
the first missing bit in order 1,2,4, or repeat the replacement if
none is missing. This rule produces one family per sequence, not
all matrices. The true type gets 7 at the valid column.

| n | a | b | all 2n essential | kept | lost |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 | 6 | 3 | 3 | 6 | 36 |
| 3 | 18 | 9 | 6 | 18 | 216 |
| 4 | 24 | 57 | 54 | 228 | 2280 |
| 5 | 30 | 213 | 90 | 1065 | 12780 |
| 6 | 36 | 693 | 90 | 4158 | 58212 |
| 7 | 42 | 2145 | 0 | 15015 | 240240 |

Here c and d are zero by construction. Removing one rejection in
each b preserves fixation only at the n true-row entries. All
2n(n+1) other removals give an alternative. Checked propagation by
explicit pairs and every single provider deletion for the minimal
examples. Base sequences 11, 124, 1122, 11224 and 112244 attain
the respective bounds for n=2 through 6. Append a constant column
of ones to the last case. It is removed immediately, leaving the
same twelve essential types. Thus n=7 has exact maximum twelve.

Next, when the bound is short by one, a provider may serve multiple
columns. Determine whether that shared dependency permits 2n - 1
essential types at n=8, or sharpens the upper bound further.

To rule out 2n - 1 for n >= 7, all columns must survive. Among the
2n nonbase requirements either one has multiple providers and all
others have distinct sole providers, or all are unique and just
one row owns two requirements.

In the first case set aside the column with the multiple providers.
If three ordinary columns share a base, delete one and its two
owners as before. At most one of the three choices can remove all
providers of the multiple requirement since the owner pairs are
disjoint. Otherwise the ordinary columns have exactly two of each
base. They sustain their own owners without the exceptional column,
since every owner sees all three bases even after its one change.

In the second case choose a base occurring at least three times.
If at least two of its columns are untouched by the shared owner,
delete one untouched column with its owners. The shared owner still
sees the base in the other untouched column, and every other
remaining row changes at most one entry. The only remaining case
has exactly three occurrences, two touched by the shared owner.
Any other repeated triple could be used instead, so the counts
must be 3,2,2. Delete a touched column and only its nonshared owner.
The shared row still sees all three bases in untouched columns,
and the other remaining rows see the deleted base at least once.
In every case a smaller supported set retains invalid inputs.

Thus the maximum at seven is twelve. For n >= 8 the bounds so far
are max(12,n) through 2n - 2. Next, investigate the two-requirement
deficit at eight and seek a general bound by counting shared owners.

### Eight invalid inputs still require at most twelve impossible types

Run `ruby verification/experiments/keystone_backbone/core_templates.rb`.
Keep the preceding unique-solution model. This is a finite exclusion
proof over necessary conditions, not a count of query outcomes.
A minimal set of 13 or 14 impossible types must use all eight
invalid inputs. A supported subset using fewer would contradict
either type minimality or the seven-input bound. One can pad with
constant discarded columns to use that bound. The previous proof
already excludes 15 and 16.

Each column has two requirements beyond the true row's base bit.
Assign one distinct private requirement to each impossible type.
Write d for the number of unassigned requirements (2 or 3).
Only those free slots may have additional providers. Up to renaming
bits and ordering columns, enumerate the base multiplicities in
descending order and all choices of d slots. Each row changes the
base at its assigned slot and optionally at free slots in other
columns. It needs at least two colors since the valid input adds
at most one.

For each free slot designate any actual provider. Delete any one
invalid column j. Some designated provider for a requirement outside
j must lose a bit. Otherwise those providers alone still sustain all
remaining columns and themselves. Thus j must carry a unique color
in that provider's row. Ignoring the valid column only enlarges the
possible losses. The first screen unions all possibilities for
private slots and chooses one loss mask per free slot. The second
requires consistent row patterns and prevents designating two
different rows for the same slot. It searches for a cover of the
eight deletions by these masks. Unused designations are allowed,
so passing is necessary only.

| impossible types | templates | first screen | consistent cover |
| --- | ---: | ---: | ---: |
| 14 | 1200 | 0 | 0 |
| 13 | 5600 | 232 | 16 |

All 16 survivors have base counts A,A,A,B,B,B,C,C and one free
slot per A column. Consider deleting a B column. Each row still
sees B and C since only one private change is possible among the
B and C columns. Only the private A provider in the deleted column
can lose a color. To lose A it must occupy all three free slots.
This must hold for each of the three B columns. Consequently after
deleting any one B column its potentially lost row is redundant
at every free slot, with the other two providers still present.
All remaining columns sustain themselves, a contradiction. The test
also checks these possible loss patterns individually.

For a lower bound append two constant columns of ones to the
six-column example. All twelve types are still essential. This
one control has (a,b,c,d) = (0,1,0,0), with eight single rejection
removals preserving fixation and 108 giving alternatives. As before,
the bound concerns the largest inclusion-minimal set. The screen
makes no claim about frequency in application code.

Next, replace the finite template search by an argument for groups
of columns with repeated base colors. Determine whether nine invalid
inputs can force more than twelve impossible types.

### Nine invalid inputs raise the maximum to thirteen

Run `ruby verification/experiments/keystone_backbone/core_dependencies.rb`.
Use the same three-table, unique-solution, one-rejection model.
The explicit WITNESS matrix has 14 rows and ten columns including
the real type and input. Pair propagation retains every value.
Deleting any one impossible type leaves only the true cell. Checked
with both bit unions and explicit pair iteration. For this witness
(a,b,c,d) = (0,1,0,0). Removing a rejection preserves the fixed type
in nine true-row cells and gives an alternative in 130 others.

For the upper bound use a minimal supported set of invalid columns
along with the minimal type set. Any solution with more than twelve
essential types needs all nine columns by the preceding result.
Assign each impossible row one private requirement as before. For
each column j, deleting j must kill every provider of at least one
requirement outside j in the first row pruning step. Otherwise the
surviving rows support all other columns, contradicting minimality.
A provider can die only if its color at j occurs just once among
invalid columns. Ignoring the valid column relaxes this requirement.

Enumerate the possible row patterns independently. For each j branch
on which outside requirement fails. For that choice remove every row
pattern that supplies the requirement without a unique color at j.
Reject a branch if a row has no pattern or a requirement has no
possible supplier. Skip requirements with a guaranteed surviving
supplier. No branch is discarded on the assumption that different
suppliers must have the same pattern. The screen is necessary only.
Sort free-slot masks within each base color to remove equivalent
column permutations.

| essential types | templates | pass necessary conditions |
| --- | ---: | ---: |
| 16 | 202 | 0 |
| 15 | 514 | 0 |
| 14 | 1095 | 0 |

The earlier bound excludes 17 and 18. No cutoff. For a positive
control the 13-type witness passes with five free requirements.

A general bound follows from repeated base colors. Write s for the
minimal number of invalid columns, t for essential impossible types
and d = 2s - t for free requirements. At least s - d columns have
both requirements assigned to distinct private owners. Among these
columns consider a base color occurring at least three times. On
deleting any one such column, only its own two owners can lose a
color. Every other row still sees that base since it changes at most
one of the remaining columns of that group. The lost requirement
outside the column must therefore be free, since each of those two
owners has its assigned requirement in the deleted column. Different
deletions in repeated groups require distinct free requirements,
because their possible lost provider sets are disjoint.

If a repeated group exists, at most four fully assigned columns lie
outside all repeated groups. Hence s - d <= d + 4. Otherwise at
most six columns are fully assigned and t <= s + 6. For n >= 8
invalid inputs both bounds imply t <= floor(3n/2) + 2 since s <= n.
This argument uses no template enumeration. It improves the former
2n - 2 upper bound for n >= 9 but leaves a gap to the examples.

Next, examine the five free requirements of the new witness. Can
its pattern be extended to arbitrary n with more than n essential
types, and how much of the repeated-group bound is attainable?

### Extending the thirteen-type example by a path

Run `ruby verification/experiments/keystone_backbone/core_paths.rb`.
The nine-input witness becomes a path after swapping its third and
fourth invalid columns and reordering rows. Replace its middle five
inputs by m >= 1 inputs. Keep two left and two right inputs, four
impossible rows for each end and one impossible row per middle input.
Thus n = m + 4 invalid inputs give n + 4 impossible types. The only
real cell is still (0,0). Bits denote the three supported pairs as
before. The generator is the explicit matrix specification.

Each middle column i needs its own row for bit 2. That row needs
bit 4 either at a specified distinct successor column or, for a
terminal, at the valid input. Allow any such choice independently.
Every full matrix passes pair propagation. The minimum number of
impossible types needed to retain a miss is the smaller of

* the length of a shortest directed cycle, if any,
* eight plus the number of vertices from the first middle input
  through its terminal, if that path terminates.

Indeed either left column forces the other through the unique bit 1
of its bit 2 provider. Its bit 4 provider needs a right column for
bit 2. Either right column forces the other, and the last right
column's bit 4 provider needs a left column for bit 1. Thus using
any end column requires all eight end rows. The first right column's
bit 1 provider needs the first middle column for bit 4. Now follow
the forced successor chain. If it terminates, those rows and the
eight end rows suffice since the end rows supply bit 4 throughout
the middle. If no end column survives, each retained middle column
needs a predecessor for bit 4, so a finite nonempty set contains a
cycle. A cycle alone suffices because its rows obtain bit 1 at the
valid input. This also handles paths that enter a cycle.

Consequently every impossible type is essential iff the first
middle input starts a path visiting all m vertices and terminating.
This gives (m-1)! such assignments among m^m. Checked all row subsets
up to the first surviving size for every assignment at m=1 through
3, the full histogram through m=6, and every single row deletion
on terminal paths through m=18.

At m=6 the synthetic population has (a,b,c,d) = (0,46656,0,0)
by construction, no cutoff. Only 120 need all fourteen impossible
types. In contrast 17835 have a two-cycle and need only two.
Removing a single rejection kept 466560 and lost 7185024 across b,
since only the ten true-row changes per instance preserve fixation.
The counts describe this constructed family, not all matrices.

For n >= 9 the general lower bound improves to n + 4. The previous
upper bound is floor(3n/2) + 2. Next, test whether more than four
extra rows can be forced by replacing the two end pairs or prove
that the four end columns exhaust the possible surplus.

### Sharp general bound by grouping private requirements

Run `ruby verification/experiments/keystone_backbone/core_groups_test.rb`.
In the same unique-solution three-table model the maximum is
exactly n+4 for every n >= 9. The path supplies the lower bound.
Here is an upper bound independent of template enumeration.

Restrict to a minimal set of t impossible rows and the s surviving
invalid columns. Assign each row one requirement it alone supplies.
A column has zero, one or two assignments. Start a group for each
doubly assigned column with both owners. If a singly assigned
column's other requirement has all its suppliers in one group,
attach the column and its owner there. If both requirements of an
unassigned column each have all their suppliers within a single
group (possibly different groups), join the groups and attach the
column. Repeat to exhaustion. Discard from consideration any group
containing every supplier of one requirement of a remaining
unassigned column.

This leaves at least t-s groups. Initially the count is t-s plus
the number of unassigned columns. Each such column costs at most
one group, either by joining or by disqualifying one group. Rows
outside a retained group see only base colors in its columns.
Deleting one group leaves every outside column fully supplied by
outside rows. For pending columns this follows from exhaustion and
the discard rule. For grouped columns it follows by construction.

Suppose t > s+4. There are at least five retained groups. Each
group must contain a base color found in at most two groups.
Otherwise deleting it leaves each outside row seeing every lost
color in another group outside its own, contradicting minimality.
Three colors therefore give at most six groups and all colors must
be rare. Their group occurrence counts are 2,2,2 or 2,2,1.

With 2,2,2 select one column per color per occurrence. Choose two
providers per selected column. Every chosen row sees every color
outside its own group. These at most twelve rows suffice.

With 2,2,1 each group is monochromatic. Choose one column in each
group, choosing an original doubly assigned column in the unique
C group. Its two owners are the only rows lacking C there. Select
two providers per column, at most ten rows. All see A and B in
other groups. If either C owner still needs C, include a column
witnessing it. One common witness costs at most two more rows.
If both need separate witnesses, each witness already has two
different colors from the owners, so costs at most one more row.
All new rows see C at the chosen C column. Again twelve suffice.
Thus t <= max(12,s+4), proving the claim since s <= n.

Tests cover joins, discards, separate C witnesses, 729 variations
of an additional column and the path family. The eighteen path
controls give (a,b,c,d) = (0,18,0,0). As in the preceding entry,
each single relaxation preserves fixation precisely in the true row.
This theorem is limited to the synthetic support model.

Before every new round read all new ticket comments, including
non-report comments. Next prioritize the coordinator's proposal on
sigfactory-1689. Compare forward evidence alone, required methods
alone and their intersection on identical sites and candidates.
Separate the successful-call assumption, count new joint-only
fixations and record dynamic dispatch and method_missing controls.

### Coordinator proposal: forward results crossed with required methods

Checked new ticket comments before starting. Run on the four pinned
source roots described above, using installed RBS 4.4.0 core declarations.

```sh
ruby "$b/message_intersection_test.rb"
ruby "$b/message_intersection.rb" "$root1" "$root2" "$root3" "$root4"
```

Reuse Chain::Source with branch, short_circuit and receiver enabled.
Query the same 183 message result positions as Dispatch, and separately
all lexical instance fields in unique instance bodies plus field
endpoints. The populations can overlap. This gives 575 fields, 227
with demands. The earlier Keystone report used 573 fields and generated
class inventories. No lookup cache was available here. Neither identity
of the 227 sites across studies nor reproduction of its 87/78 counts
is claimed. No application was loaded. Within each comparison, sites
and the per-application domain are identical for all three treatments.

F is the union of one-step forward outcomes using closed sources and
literals, splitting bool into true and false. An opaque input or an
unknown implementation admits the entire domain. Unlike the old
Graph.close comparison, a singleton of this union counts as forward
even in the lexical sensitivity run. R requires the same receiver label
to support all direct ordinary method names recorded at the slot.
The base inventory includes lexical definition owners, literal types
and six standard atoms. Count a name as supported if listed directly
on the lexical instance owner, in its RBS core instance definition or
on Object. This last fallback assumes ordinary Object behavior.
The wide inventory adds all 316 RBS core class names with literal
aliases normalized. The two outside labels in the next widening
represent distinct possible implementations supporting every name.

Each query enumerates candidate labels independently. A label is a
joint solution exactly when it belongs to both sets. Excluding the
sole member leaves no solution. Joint-only fixation requires both
sets to have alternatives and exactly one common label. These unary
constraints can also be solved by local intersection. This would be
a gain over forward-only evidence, not over closure that already
intersects both directions.

Open implementation lookup, no successful-call premise, F only:

| sites | a | b | c | d empty |
| --- | ---: | ---: | ---: | ---: |
| results | 0 | 0 | 183 | 0 |
| fields | 50 | 0 | 525 | 0 |

Conditional on successful lookup, stable label across demanded uses,
and completeness of the modeled names, results follow below. R alone
starts from the whole domain, so its singleton counts as b relative
to no forward evidence. In both, a requires the F singleton to survive.
No cutoffs. The final column counts only b absent from R alone.

| sites | inventory | evidence | a | b | c | d empty | joint only |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| results | base | R | 0 | 8 | 148 | 27 | 0 |
| results | base | both | 0 | 8 | 148 | 27 | 0 |
| results | wide | R | 0 | 1 | 161 | 21 | 0 |
| results | wide | both | 0 | 1 | 161 | 21 | 0 |
| fields | base | R | 0 | 39 | 385 | 151 | 0 |
| fields | base | both | 49 | 38 | 337 | 151 | 0 |
| fields | wide | R | 0 | 26 | 415 | 134 | 0 |
| fields | wide | both | 49 | 25 | 367 | 134 | 0 |

Checking each base singleton for the same surviving label on widening
retains 1/8 result extras, 24/39 R-only fields and 23/38 joint fields.
Two new joint field singletons arise from previously empty intersections.
Allowing two outside implementations leaves no b in either population.
Both then give (0,0,183,0) and (49,0,525,1). Allowing dynamic methods
on known classes too restores F exactly. Closed lexical dispatch also
gave zero joint-only sites. Empty models diagnose assumptions or gaps
in the inventory, not application faults.

Why zero? All 46 demanded results and 224 of 227 demanded fields
have full F. Two fields have a singleton F, one agreeing and one
conflicting with R. The only proper nonsingleton F has true and
false and requires !, supported by both. On the 227 demanded fields
alone base F/R/both give (2,0,225,0), (0,39,37,151), (1,38,37,151).

Shop supplies a positive control. Writes give A or B and shop_price
is declared by A and C. Only A survives even after adding unknown
classes outside F. Adding the method to B destroys fixation. A
method_missing fallback or define_method on B makes the lexical
absence test invalid even when the call succeeds. Calls can also
fail, be unreachable, or operate on different writes. No runtime
type or production change follows.

Next, for the 224 demanded fields with full F, separate unknown
writes from missing writes and unclosed sources. Test finite
multi-label propagation through those sources without dropping
opaque alternatives. Keep the same sites and report joint-only
changes separately from method-only wins.

### Do finite upstream domains help the 224 open fields?

No new ticket comments at start. Run on the same four static roots.

```sh
ruby "$b/field_domains_test.rb"
ruby "$b/field_domains.rb" "$root1" "$root2" "$root3" "$root4"
```

Keep the 227 demanded fields and the wide inventory of the preceding
experiment. For the 224 whose earlier forward set was universal,
classify the immediate edges in priority order. There were 34 fields
absent from graph rows, 11 marked no visible write, 11 with only
container stops, 139 with another stop (possibly mixed), 6 with a
dispatch edge but no stop, and 23 remaining upstream references.
A missing graph row does not imply absence of runtime writes.

Propagate finite unions to convergence from the full domain. A
single opaque alternative keeps a union open. Cycles without
independent closure remain open. Dispatch follows only the original
closed receiver and otherwise stays unrestricted. Compare leaving
container literals opaque, treating each as either Array or Hash,
and retaining its actual syntactic constructor. Unknown writes
are never dropped. R keeps the same method-name assumptions and
label inventory. No observed runtime values enter the comparison.

| evidence | a | b | c | d empty | joint only |
| --- | ---: | ---: | ---: | ---: | ---: |
| original or union F | 2 | 0 | 225 | 0 | 0 |
| coarse F | 2 | 0 | 225 | 0 | 0 |
| literal F | 13 | 0 | 214 | 0 | 0 |
| R only | 0 | 26 | 67 | 134 | 0 |
| original or union F and R | 1 | 25 | 67 | 134 | 0 |
| coarse F and R | 1 | 28 | 64 | 134 | 3 |
| literal F and R | 10 | 24 | 59 | 134 | 0 |

No cutoffs. F alone needs no successful-call premise. R assumes
successful calls, stable slot identity and complete modeled method
names. No field narrowed by propagation alone. Both container modes
narrowed eleven. Of four coarse container singletons, one Hash was
already fixed by R. One other Hash and two Arrays were joint only.
Each agrees with literal F alone. The remaining two Array conflicts
in addition to the earlier conflict include present?, missing from
the core inventory. These are model conflicts, not runtime errors.

Adding two unknown implementations to the inventory leaves four
of the 28 coarse extras and none of the 24 literal extras. All four
container cases survive adding nil as an extra forward possibility.
All four lose fixation under an opaque outside write admitting the
unknown labels or unrestricted dynamic support on known classes.
Thus the three joint-only cases measure a deliberately coarsened
baseline. There is no gain over reading the literal kinds.

In Shop a helper genuinely returns either literal kind. Its field
requires key?, also supported by other inventory classes. The joint
answer is Hash, even with two outside labels, since neither can
flow through the helper. Assuming dynamic support on Array destroys
this result. A separate opaque branch prevents the same conclusion.

Next, trace the 139 other stops and 23 upstream references to the
first missing source facts. Check whether static constructor and
local-binding evidence can expose a real multi-label choice on
the same demanded fields while retaining all unknown alternatives.

### One joint-only field projection under a negative nil constraint

No new ticket comments at start. Run on the same four pinned roots.

```sh
ruby "$b/field_origins_test.rb"
ruby "$b/field_origins.rb" "$root1" "$root2" "$root3" "$root4"
```

Reuse the same 227 demanded fields, checking both identities and
method sets after Chain::Locals substitution. Align all four runs
on the wide RBS inventory plus all external constructor names in
either scan. Retain opaque alternatives. The ordinary constructor
experiment assumes lexical constants resolve as spelled and a normal
new returns an instance of that class, even where the initializer
is external. The control leaves these unknown. Locals require a
single dominating assignment, stable binding and no hidden writes.

Among the 139 stopped fields, first unresolved causes were receiver
41, external call 25, complex store 14, local 12, constructor 8,
complex call 8, dispatch 1, control flow 1 and mixed 29. The 23
upstream cases led to missing calls 7, receiver 5, local 3, dispatch,
missing write, expression and external call one each, and mixed 4.
Four direct local substitutions still reach two receiver barriers,
one external call and one dispatch. Substitution changes no counts.

Two distinct successful-call models are compared. Closed names use
the previous inventory. The negative test assumes only that nil
cannot receive an ordinary call absent from the RBS NilClass method
set. It retains every other label as possible, including unknown
classes. In both models the call requirements apply to the queried
receiver value. F alone does not require successful receiver calls.

| constructor | evidence | a | b | c | d empty | joint only |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| opaque | F | 13 | 0 | 214 | 0 | 0 |
| ordinary | F | 20 | 0 | 207 | 0 | 0 |
| either | closed R | 0 | 26 | 67 | 134 | 0 |
| opaque | F and closed R | 10 | 24 | 59 | 134 | 0 |
| ordinary | F and closed R | 11 | 23 | 58 | 135 | 0 |
| either | negative R | 0 | 0 | 227 | 0 | 0 |
| opaque | F and negative R | 13 | 0 | 214 | 0 | 0 |
| ordinary | F and negative R | 20 | 1 | 206 | 0 | 1 |

No cutoffs. The negative test rejects nil at 213 sites. Adding two
outside implementations leaves the one negative joint answer intact,
while all closed-name b labels lose uniqueness. Permitting dynamic
support on nil or reopening the factory removes the negative result.
The extra is an intersection gain over the field-wide forward domain.
Ordinary local filtering with both constraints computes it too.

Seven constructor domains became singletons. The eighth was exactly
nil or a named database class. The recorded inventory lacked a
required method even on that class, so closed lookup gave no model.
Under the negative premise nil fails and excluding the class leaves
no witness. This is conditional on a successful receiver lookup.
Shop reproduces the distinction with Product.new and shop_price.
An override returning another object, a second writer returning
Alternate, or method_missing on nil can break the conclusion.

The actual source also resets the field to nil. It therefore cannot
be called globally non-nil. A guard of the form condition or !field
precedes the ordinary call. On the taken branch the final field
store constructs the instance. On fallthrough the field was truthy.
With ordinary truth tests, normal completion and no intervening
mutation, a path-sensitive forward analysis should recover the
same receiver without assuming the final call succeeds.

Next, test this stronger forward control mechanically across the same
sites. Separate the guard, overwrite order and intervening calls,
and keep the success assumption out of the control.

### Does the successful-call example survive ordered forward flow?

No new ticket comments at start. Run on the four pinned roots.

```sh
ruby "$b/field_join_test.rb"
ruby "$b/field_join.rb" "$root1" "$root2" "$root3" "$root4"
```

Keep the ordinary-constructor and local-binding assumptions from the
previous round. Check that direct ordinary sends reproduce exactly
the earlier field identities and demanded name sets. Separate 881
syntactic receiver reads across those 227 fields. Apply a negative
nil requirement only to the send at that read. For field summaries
union the allowed outcomes across reads. This differs from requiring
one value to support all methods throughout the field's lifetime.
These unions cover the queried sends, not every possible field read.

One site matches the narrow forward control. A top-level if without
else immediately precedes a direct call or its assignment to a local.
Its predicate ends in !field along the right spine of OR. The taken
arm's last direct write to that field constructs an instance, and
no further explicit write to that field occurs in the arm. The
following code contains one intervening call after that store.

For incoming labels F and constructor label L, the receiver on
normal paths belongs to {L} union (F minus nil and false). This
uses ordinary negation, lexical identity, no hidden transfer or
mutation, and the post-store value surviving to the receiver.
The skipped arm implies truthiness regardless of the earlier OR
terms. The last store supersedes the earlier nil reset. Neither
inference assumes the final send succeeds. With F = {nil,L}, this
bound is a singleton. An intervening callback clearing the field
restores nil even after a successful construction.

| receiver control | a | b | c | d empty |
| --- | ---: | ---: | ---: | ---: |
| unrefined, no success premise | 75 | 0 | 806 | 0 |
| ordered stable, no success premise | 76 | 0 | 805 | 0 |
| unrefined plus negative nil test | 75 | 1 | 805 | 0 |
| omit guard or omit store order, plus test | 75 | 1 | 805 | 0 |
| intervening call may restore F, plus test | 75 | 1 | 805 | 0 |
| ordered stable plus test | 76 | 0 | 805 | 0 |

No cutoffs. Each b survives adding two outside inventory labels
under the same write coverage. As before, opening the constructor
or allowing nil to support the missing method removes the extra.
The field unions give (20,0,207,0) in all modes. In particular the
guard itself can read nil. The prior pooled b does not demonstrate
a field invariant. The synthetic Shop check enumerates both flags
and both initial values with a preserving or clearing callback.
Other shapes retain their incoming sets, so this comparison only
measures the specific pattern.

Next, examine the remaining ambiguous receiver reads for explicit
path tests and reaching stores. Separate results requiring call
stability from ones justified without crossing another call.

### Receiver flow across ordinary calls

No new ticket comments at start. Run on the four pinned roots.

```sh
ruby "$b/receiver_flow_test.rb"
ruby "$b/receiver_flow.rb" "$root1" "$root2" "$root3" "$root4"
```

Use the same 881 receiver positions. Analyze each field separately
from its ordinary-constructor domain at method entry. Recognize
ordered statements, simple literal and constructor overwrites, if
and unless joins, returns, short circuits and direct truth, ! and
nil? tests. Assume ordinary predicates and sequential execution.
Record the receiver before argument evaluation. Unknown expressions
and blocks restore the field domain. Unvisited reads retain their
earlier domains. 592 reads were reached by the walker, 289 retained
the fallback. This is syntactic coverage, not runtime reachability.

Below a is independent of final send success. Apply the earlier
conditional nil exclusion only after collecting each read's forward
domain. Without it, move each b to c. No empty forward domains or
cutoffs. The call controls concern non-block calls outside recognized
tests. Same means a syntactically direct receiver read of this field,
other includes implicit calls. Both classes can cause reentrant writes.

| forward control | a | b | c | d empty | narrower than prior |
| --- | ---: | ---: | ---: | ---: | ---: |
| prior | 75 | 1 | 805 | 0 | 0 |
| guards only | 75 | 1 | 805 | 0 | 6 |
| stores only | 78 | 1 | 802 | 0 | 3 |
| guards and stores, barriers | 78 | 1 | 802 | 0 | 9 |
| preserve constants alone | 78 | 1 | 802 | 0 | 9 |
| preserve same calls alone | 78 | 1 | 802 | 0 | 9 |
| preserve other calls alone | 81 | 1 | 799 | 0 | 14 |
| preserve both call classes | 93 | 1 | 787 | 0 | 38 |
| preserve calls and constants | 94 | 0 | 787 | 0 | 40 |

The single b in each applicable row survives adding two outside
inventory labels. Under the strongest preservation control it
becomes a. All nineteen new forward singletons there are named
labels outside the small primitive list. Three survive call barriers,
three more need only other-call preservation, twelve require both
call classes under the constant barrier, and one needs the stronger
control. Reopening external constructors and disabling local new
refinement even under full preservation gives (47,0,834,0).
These are sensitivity comparisons, not evidence of effect freedom.

Shop checks an intervening notification, an explicit later reset,
an opaque write and a block. A call in a send argument can reset
the field after the receiver has already been evaluated. Moving
that call to the preceding statement invalidates the strong update
unless it preserves the field. Unknown dispatch, implicit coercion
effects and hidden writes remain outside the proof.

Next, audit the twelve gains requiring both call classes. Count
which calls can be linked to a lexical body, whether any path
writes the field, and whether a conservative effect check preserves
any gain without assuming all calls are harmless.

### Which calls are necessary for the twelve conditional gains?

No new ticket comments at start. Run on the four static roots.

```sh
ruby "$b/call_effects_test.rb"
ruby "$b/call_effects.rb" "$root1" "$root2" "$root3" "$root4"
```

Keep constant barriers. Select each receiver fixed when both call
classes preserve the field but ambiguous under either class alone.
Replay with one syntactic call at a time restoring the incoming
field domain while retaining other preservation assumptions.
Count a dependency if that receiver's singleton changes. This
establishes individual necessity within this model. It does not
establish that all remaining calls are harmless together.

All twelve reads across three fields depend individually on calls
of both classes. There are 80 call/read pairs at 40 distinct calls.
For direct sends to the field, use the receiver singleton at call
entry, before arguments. Otherwise use Chain::Source lexical origin.
The results are conditional on that proposed dispatch.

| distinct calls | unknown owner | owner but no body | body with nested sends |
| --- | ---: | ---: | ---: |
| same field | 0 | 9 | 3 |
| other | 16 | 6 | 6 |

The nine matched calls reach six distinct lexical definitions.
No direct same-name field write or detected nested write was found
in those checks. All remain opaque. Of the twelve targets, five
have both lookup gaps and no matched body, five have both gaps
and a matched body, one has only the owner gap plus a body, and
one has only the definition gap plus a body.

As a control preserve only a unique simple positional body with
a restricted syntax of reads and literals or recursively checked
self sends. Reject writes, cycles, blocks, missing callees and
unsupported syntax. With the earlier constructor and predicate
premises, exact lexical dispatch and no implicit effects, this
recovers zero of twelve. Across 881 reads (a,b,c,d) remains
(78,1,802,0) with successful nil exclusion and (78,0,803,0)
without. The one extra survives two outside labels as before.
Absence of a visible write alone cannot justify preservation.
Shop recovers a later read across two simple bodies, then loses
it when a helper calls a reset or unknown callback.

Next, distinguish restoring the whole field domain from admitting
only a specific additional write. For each conditional gain ask
which alternative labels can actually reach it and whether the
required method excludes them, keeping the unrestricted control.

### Site ranking, round 1 under the updated objective

Checked all new ticket comments first. No new instructions there.
Run on the same four pinned source roots with installed RBS core.

```sh
ruby "$b/site_ranking_test.rb"
ruby "$b/site_ranking.rb" "$root1" "$root2" "$root3" "$root4"
```

Tracking starts at 0 of provisional 40, unchanged this round.
Count (application, lexical slot) once, including 2312 method results,
1155 formal parameters and 575 fields. This 4042-site population
extends the earlier field-only and receiver-only studies. No credit
for a read or a forward-only improvement. The source graph has
field slots without equations. They start unrestricted.

For reproducibility the common conditional model has three premises.

1. Coverage and identity. The lexical normal-flow edges and
   substitutions apply to the named slots and cover possible inputs.
2. Ordinary construction. Constants and new have their modeled
   identities, including the external constructors.
3. Type domain. The nominal labels represent the relevant alternatives.
   Add two unrestricted outside labels to every open domain for the
   sensitivity check. These labels accept all method names.

Forward F uses the preceding finite union table, leaving unknown
paths open. Additional E selects a family of equations. The fourth
premise for the top family is uniform return type across all inputs
of a multi-edge return row, including branches and short circuits.
It is a hypothesis to challenge, not a fact of Ruby. Parameter and
field trials instead assume analogous uniformity of actual arguments
or writes. Copy selects single-input equations. The demand trial
assumes successful sends and complete known name inventories, while
permitting outside labels on widening. The all-equations row combines
families and is not ranked against individual mechanisms.

Each chosen row equates the target with every known transferred
source and literal. Opaque edges and unresolved message results
contribute no equality. E alone uses no forward bounds. F and E
intersect the bounds and selected constants throughout each equality
component. Every remaining label gives a simultaneous solution on
that component. An empty component is recorded as d at all its sites.
There is no whole-application solution claim. Ranking uses all-on
conditional potential within each family, not an upper bound over
subsets of equations, since dropping conflicts can restore solutions.

| family | a | b | c | d empty | b same after widening | joint only retained |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| F only | 282 | 0 | 3760 | 0 | 0 | 0 |
| returns | 282 | 286 | 3446 | 28 | 286 | 0 |
| fields | 281 | 56 | 3692 | 13 | 56 | 0 |
| parameters | 282 | 31 | 3729 | 0 | 31 | 3 |
| methods | 270 | 76 | 3321 | 375 | 0 | 0 |
| copies | 282 | 0 | 3760 | 0 | 0 | 0 |
| all equations | 281 | 408 | 3308 | 45 | 408 | 0 |

No cutoffs. Returns E alone gives (0,296,3718,28) relative to
unrestricted slots. F and E together add 283 results, two parameters
and one field over F. All 286 were already singleton under E alone.
Removing return uniformity restores F, hence no verified extra with
zero additional premises. Of the 286, 249 are nil, 18 String, five
true, five false and nine other. Removing equations with opaque or
message inputs retains 59 identical labels. Removing rows with direct
nil retains 37. Removing both retains only four, in two groups.

One remaining group joins an interpolated String with a parameter
returned unchanged on the other arm. Shop shows why this cannot force
an unknown argument to String. A non-String argument is admissible
without uniformity. The other group joins container literals to a
method ending in a sort and reverse chain. Checking that method
independently could instead make this a forward result. No inferred
application type is recommended. These four do not meet the threshold
for a separate follow-up family.

Next check the return family against disjunctive normal paths and
direct evidence of mixed outcomes. Count this as the first unchanged
round. Move to fields after three unchanged rounds at the latest.
Review progress on round ten. The ranking is on ticket sigfactory-1689.

### Round 2 — Can finite normal paths justify the return ceiling?

Run `ruby verification/experiments/keystone_backbone/return_witnesses.rb /tmp/backbone.r60xNv/*-src`
on the same four roots. Keep the three shared premises of round 1.
Replace uniformity with one premise requiring finite justification
of normal outcomes. Trace each root separately, union alternatives,
allow both fresh labels at opaque endpoints and give a pure cycle
no normal outcome. These are model paths, with no claim of joint
execution or branch feasibility. A recursive choice of an integer
or another call illustrates where finite support could narrow F.

On 4,042 slots with both fresh labels, F gives (282,0,3760,0),
finite expansion of multi-return rows alone (0,10,4032,0), and
full finite expansion (282,0,3760,0). No cutoff or domain reduction
versus F in the last run. Removing finite support changes no count.
The ten isolated singletons are already forward results.

Removing uniformity admits both the proposed label and an alternative
at all 286 prior gains. Opaque endpoints occur directly at 252 and
only downstream at 34. Of these 286, 44 lack any concrete endpoint
and 242 support only the proposed label concretely. In 187 the final
conditional lacks an else and the proposed label is nil. Separately,
27 of 501 multi-return rows reach distinct concrete labels, including
26 empty under uniformity. This warns against generalizing equality
even where no opaque endpoint is needed to exhibit diversity.

Second unchanged round. Verified gains remain zero. Next move to
the 56 field candidates and test whether write order rules out
alternatives across all reads while retaining possible entry states.

### Round 3 — Does local write order support field uniformity?

Run `ruby verification/experiments/keystone_backbone/write_order.rb /tmp/backbone.r60xNv/*-src`.
Same slots, three shared premises and two fresh labels. The fourth
trial premise is a common label for multiple visible field inputs.
Counts (forward, extra, alternative, empty) are F (282,0,3760,0),
field equations alone (0,84,3947,11), both (281,56,3692,13).
No cutoff. Removing the fourth premise loses all 56 gains.
One forward singleton also becomes inconsistent under equality.

The 56 comprise 52 fields, three results and one parameter. Among
the 52, nine lack explicit reads, 14 have no read with an earlier
textual write in the same method, 14 have partial coverage and 15
have complete textual coverage. A conditional store can be skipped.
No field among the 52 has every read as a bare expression or direct
call receiver immediately after a matching top-level assignment.

Across all unresolved fields with explicit reads in unique instance
methods, 126/336 have some earlier textual write and 78/336 have
one for every read. Only one passes the adjacent screen and its RHS
is conditional. Compound updates count as reads and possible writes.
This screen cannot exclude entry values generally, implicit accessor
reads or different types stored between reads. Even a precise read
would not certify every write. Defer the adjacent family below ten.

Third unchanged round. No verified gains. Move to parameters (31),
especially the three gains requiring both equations and F. Check
whether independent call sites can supply different argument types.

### Round 4 — Must callers agree on a nominal argument type?

Run `ruby verification/experiments/keystone_backbone/argument_support.rb /tmp/backbone.r60xNv/*-src`.
Keep the same three common premises, 4,042 slots and two fresh labels.
Trial premise four equates the visible inputs of each multi-input
parameter. F, equality alone and both give (282,0,3760,0),
(0,40,4002,0) and (282,31,3729,0). No cutoff. Three need both.
Restricting equality to pass edges retains 20 of 31.

Deleting one parameter equation at a time, 20 of 128 equations
individually matter somewhere (17 pass, three constructor). Of 31
gains, 22 depend on one individually necessary equation, seven on
two, one on three and one survives every single deletion. This does
not imply independence of the full family. Removing all 128 loses
all 31. All reach opaque endpoints allowing fresh labels and 12
lack even one concrete endpoint. None reaches a different concrete
label within this graph.

Source inspection of the three joint gains in Lobsters explains why
uniformity is risky. The story thread query accepts an array and
also the result of ordering a has-many association. It uses filter_map,
which does not require an Array. Under ordinary Rails semantics the
ordered relation gives a different class. In the other pair a lookup
assigns first before testing the field. A failed lookup can store nil
even if a callback prevents that value reaching the moderator action.
A successful argument therefore cannot certify the entire field.
These are static checks, with no Rails contract added to the counts.

Fourth unchanged round overall, first for parameters. The leading
families exhausted their unverified equality ceilings. The model
lacks path-specific rejection of opaque alternatives, and restricting
the candidate list would hide that gap. Next rank explicit branch
tests and shared values across the same slots before selecting a new
family. Separate exact-class checks from subclass-admitting checks.

### Round 5 — Rank branch deletion and shared sources

Run `ruby verification/experiments/keystone_backbone/branch_ranking.rb /tmp/backbone.r60xNv/*-src`.
Keep the common three premises, 4,042 slots and both fresh labels.
Each screen adds one independent hypothetical premise.

1. Direct branch deletion, 258. Freeze F at the inputs. For each
   unresolved return with multiple edges and an if/unless anywhere
   in a unique definition, allow arbitrary nonempty subsets of edges.
   A singleton union requires and suffices to have a singleton edge.
   Of 393 eligible returns, 258 pass, including 257 ending in such a
   conditional. Only nil can be isolated at 202, multiple different
   singletons at 26. This is a per-slot oracle, not a joint solution.
   It excludes refinements inside an edge and downstream propagation.
   Separately, unresolved returns with a predicate containing a call
   named instance_of?, is_a?/kind_of?, or nil? number 0, 39 and 52
   respectively. These syntax counts can overlap and include unrelated
   predicates. A type test can select either arm for different callers.
2. Shared-source equations, 40. Select rows copying a source without
   a message to at least two distinct destinations, equating all visible
   inputs within each selected row. F, equations alone and both yield
   (282,0,3760,0), (0,40,4002,0), (282,40,3720,0). No cutoff. Requiring
   a sole input on selected rows removes all gains. Fan-out by itself
   cannot justify uniformity of unrelated inputs.

No verified gains. Next compare F, guard constraints and both using
actual predicate evidence at terminal branches. Keep both exits when
truthiness is ambiguous and count new forward facts separately.

### Round 6 — Can terminal truthiness eliminate an arm?

Run `ruby verification/experiments/keystone_backbone/tail_truth.rb /tmp/backbone.r60xNv/*-src`.
Same three common premises and fresh labels. Use Ruby truthiness on
normal completion. Treat this as a forward refinement. Evaluate
literal, assignment, parenthesized and short-circuit expressions and
consult F for represented parameter, field and direct call reads.
Leave unsupported expressions unknown. Only select an edge for a
binary row when the predicate has one truth value. A known false
method can select the else arm, but an unknown predicate can return
either truth value. New forward facts would be ineligible.

For the same 4,042 slots F, guard selection alone (no slot lookup),
and both give (282,0,3760,0), (0,0,4042,0), (282,0,3760,0). No cutoff.
All 257 terminal candidates remain undecided even before restricting
to binary rows. Outer expressions comprise 159 calls, 56 short circuits,
24 assignments, 16 variable reads and two parenthesized expressions.
Removing slot lookup changes no decision among the 257.

At 66 of 257 sites a local or instance variable read in the predicate
has a same-name, same-kind read elsewhere in the conditional. This
is a syntax screen only. Next test correlated uses with explicit
binding and mutation checks. Distinguish a shared value within one
execution from equal types across executions. No verified gain.

### Round 7 — Does the tested value flow back unchanged?

Run `ruby verification/experiments/keystone_backbone/guard_reuse.rb /tmp/backbone.r60xNv/*-src`.
Retain the three common premises. Two trial premises are stable
binding between reads and ordinary nil? semantics. Screen out nested
local reads, intervening textual writes and intervening call starts
for fields. This lexical screen cannot certify hidden effects or
evaluation order. Only project a direct read as the sole statement
of a binary arm under a bare truth or nil test. Restrict that arm
and union with the other. A nil test returning the tested value on
success and nil otherwise illustrates agreement without a fixed guard.

Of 66 returns with matching reads, 52 pass the lexical screen for
some pair, including 46 with locals. Only three return a matching
variable directly. None fits the projection. F, projection alone
and both on 4,042 widened slots give (282,0,3760,0), (0,0,4042,0)
and (282,0,3760,0). No cutoff. Dropping either premise has no effect.

Source review found two implicit nil alternatives, one after a
presence and authorization check and one after a length check on
a conversion. The third returns the original value on is_a?(String)
and a string literal otherwise. Even ordinary class membership allows
an unknown String subclass as the original value. A String upper
bound would change the exact-label metric. No verified gain.

Defer direct reuse below ten. Next move to the second ranked family
of 40 shared-source gains. Separate returns of independent calls
from multiple uses of a single stored value before enforcing identity.

### Round 8 — Which shared sources could represent one evaluation?

Run `ruby verification/experiments/keystone_backbone/shared_origins.rb /tmp/backbone.r60xNv/*-src`.
A second scan checks identical transfer rows and associates each edge
with its innermost source expression after local substitution. Group
by source and expression offset, except for unrebound parameters
grouped by parameter slot. Require two distinct destinations per
group. This overestimates common evaluations because a site can run
repeatedly. Two calls to the same method can return different objects.

Keep the three common premises and trial premise of uniform inputs on
selected rows. Of the original 40 gains, selecting only rows reached
by separate call expressions retains 22 and separate field reads
retain 18. Their union covers 40, so no overlap. Neither group
establishes value identity. Five repeated expression groups (one
with local substitution evidence) and 17 parameter groups select
49 destination rows together. None of the 40 survives that filter.
On all 4,042 slots with both fresh labels, F, filtered equations only
and both give (282,0,3760,0), (0,0,4042,0) and (282,0,3760,0).
No cutoff. Removing uniformity leaves F unchanged in this comparison.

No verified gain. The second ranking is exhausted. The model conflates
independent evaluations and may include paths with no normal value.
Next rank explicit abrupt exits and short-circuit operand restrictions
by affected unresolved slots. Compare against earlier control-flow
work and exclude gains obtainable by improved forward propagation.

### Round 9 — Normal edges and short circuits

Run `ruby verification/experiments/keystone_backbone/normal_edges.rb /tmp/backbone.r60xNv/*-src`.
Unlike the earlier Chain::Abrupt exit expansion and ShortCircuit
path exploration, keep the existing 4,042 slots, including opaque
control-flow rows. Reconstruct expression trees from the scanner and
check row equality. Preserve untraced inputs. Freeze upstream domains
with two fresh labels. Apply each transfer once at its destination.
The three common premises remain. The exit trial adds ordinary
Kernel lookup for bare or ::Kernel raise/fail, which do not return
normally. A receiver-specific raise may return and is left opaque.
Short circuits use Ruby truthiness without an additional premise.

| direct refinement | unresolved touched | narrowed incl empty | alone singleton | combined singleton | combined alternative | empty |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| F | 0 | 0 | 0 | 282 | 3760 | 0 |
| abrupt | 26 | 17 | 11 | 293 | 3745 | 4 |
| short circuit | 120 | 8 | 0 | 282 | 3760 | 0 |
| both | — | 25 | 11 | 293 | 3745 | 4 |

Alone uses direct literals and unknown upstream inputs on affected
rows, leaving others unrestricted. Empty counts match in both modes.
No cutoffs. Four empty domains represent absence of a normal result,
never a forced type. All 11 additional singletons (ten nil, one Hash)
follow by forward deletion alone. Removing the lookup premise loses
all 11. Thus direct gains rank 11 then zero, with zero verified
backbone gains for either. No default change.

Round ten should review the rankings and measure whether backward
requirements can constrain opaque endpoints by comparing independent
uses with their joint effect. Keep forward improvements separate.

### Round 10 — Joint demands and retrospective

Run `ruby verification/experiments/keystone_backbone/demand_paths.rb /tmp/backbone.r60xNv/*-src`.
Keep 4,042 slots. Add successful sends and complete known-name
inventories to the common three premises. For backward transfer add
a sixth premise that every transferred source value must support
the destination demands. This intentionally ignores path separation.
Propagate distinct names to a fixed point along direct transfers,
never across a message result. Compare the joint intersection with
each separate name applied to F on the same slot.

| transfer | unresolved demanded | multiple names | stricter than every single name | gains before widening | joint only | gains after widening |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| direct | 743 | 271 | 39 | 76 | 3 | 0 |
| sole input | 796 | 299 | 42 | 83 | 3 | 0 |
| all inputs | 822 | 316 | 47 | 84 | 3 | 0 |

Strict narrowing can include emptiness. With two unrestricted labels,
F gives (282,0,3760,0), demands alone (0,0,4042,0) and combined
(270,0,3759,13) for each transfer mode. No cutoff. The 13 empty
intersections rule out accepting this blanket premise. Of 316
multi-name slots, 315 admit both outside labels. An outside class
can implement all requested names together. Even simultaneous
requirements cannot separate two such alternatives.

Ten rounds have left verified progress at 0 of 40. Uniformity
manufactured gains across unrelated calls, branches and writes.
Normal completion improved forward analysis. Shared reads and
joint method demands did not exclude opaque alternatives. Preserve
the metric and change the question to where code can establish
a finite set of alternatives before applying use constraints.

Of 820 demanded unresolved slots admitting outside labels, the
largest single blocker categories from FieldOrigins are no visible
call (174), unresolved receiver (161), local binding (118), external
call (61), complex call (40) and dispatch (38). Another 79 have
multiple categories. These are coverage ceilings for the respective
single-category strata, not guaranteed gains. Next audit the 174
for statically recoverable callers versus genuinely open boundaries.
Count newly singleton forward results separately and retest demands
on remaining finite alternatives. No default or denominator change.

### Round 11 — Can missing callers give finite alternatives?

Run `ruby verification/experiments/keystone_backbone/caller_boundary.rb /tmp/backbone.r60xNv/*-src`.
Keep the common three premises and both outside labels. Reuse the
round 10 all-input demand list only to select the 174 sites. The
fourth trial premise is that same-name positional calls of matching
arity cover the missing callers, including new for initialize.
Ignore receiver identity for this screen. Exclude splats and keyword
hashes. Omitted calls, reflection and callback entry can invalidate
coverage. An unrelated same-name call can also prevent narrowing.

150 distinct missing parameters feed themselves and 24 other sites.
83 parameters have candidate calls, covering all missing inputs at
96 sites. Five have at least one literal argument, none exclusively
literals. Adding existing finite direct reads raises five to six and
covers at least one such argument per missing input at nine sites.
Only one parameter has bounds for every candidate. No finite
multi-label result remains in the stratum for backward selection.

On all 4,042 slots, F gives 282 singletons, direct matching with
literal inputs alone zero and F with matching 283. Alternatives
are 3760, 4042 and 3759 respectively, no empty results or cutoffs.
Removing coverage loses the one conditional forward gain. In
Lobsters the receiver comes from a ReadRibbon query under ordinary
Rails behavior. Both visible writes to the passed field are arrays.
The callee uses map after an early return. The argument already
narrows by forward transfer under the trial premise, and map alone
cannot identify an Array. No verified gain.

The nine-site screen falls below ten. Next audit the 161 unresolved
receiver sites and rank which receiver origins support finite
dispatch without discarding unknown alternatives.

### Round 12 — Receiver origins and name-only dispatch

Run `ruby verification/experiments/keystone_backbone/receiver_boundary.rb /tmp/backbone.r60xNv/*-src`.
Use round 10 demands as a stratum selector. Retain the three common
premises. Trial premise four limits unresolved receiver sends to
all same-name application instance definitions when present. Require
finite normal results from every candidate before propagating the
union. Keep unmatched sends open. Compare the traced graph to the
original before attaching expressions.

Among 161 demanded sites with receiver as sole blocker, 134 have
nested calls at every blocking send. Chain roots are implicit calls
69 (42 params), constants 38, local reads 34, field reads 10, mixed
4 and other 6. All blocking names have a visible instance definition
at 29 sites, at least one finite choice per send at two sites, and
all choices finite at zero. Iterating the trial adds no finite domain
in this stratum.

On 4,042 widened slots F has 282 singletons. Dispatch links alone
have no type seeds and admit every constant labeling, hence zero
singletons. F plus trial dispatch has 284 singletons and 3758
alternatives, no empty domains or cutoff. Both new results are
forward-only and disappear without the trial premise. Source review
shows a Writebook verifier call with a purpose keyword matched to
an unrelated one-argument generate definition. The other send is
a count refresh on a Lobsters user association. Neither is credited.

Defer the two-site finite-choice screen. Next take the 118 local
binding sites from round 10. Rank missing definitions, multiple
writes and scope barriers before projecting finite alternatives.

### Round 13 — Which binding blocks the local reads?

Run `ruby verification/experiments/keystone_backbone/local_boundary.rb /tmp/backbone.r60xNv/*-src`.
Use the three common premises and round 10 selection. The shared
trace also reproduces round 12's 161 sites and two conditional
forward gains outside them. Group each site by all blocking reads.
Prefer positive lexical depth (capture), then nested scope, then
same-name store count. Counts of writes are syntactic and do not
prove which binding reaches the use.

Of 118 sites, 44 are nested, 27 captured, 22 have no matching
store, nine have a single simple write, nine multiple writes,
three one complex write and four mixed categories. Within nested
sites 42 match explicit required block parameters. The largest
iterator screens are each (18) and map (7). Their receivers are
calls at 15 sites, local reads at seven and parenthesized expressions
at three. No direct array literal or single dominating local array
literal covers these reads. A parenthesized sum of two collections
illustrates why the element type cannot follow from container syntax.

For this literal-array screen the additional relation has no rows
in the stratum. With other sites unchanged, F gives (282,0,3760,0),
the empty relation alone (0,0,4042,0) and both (282,0,3760,0).
No cutoff, no iterator semantics needed and no verified gain.
No claim about arbitrary collection producers. Next examine the
27 captures for binding identity across scopes and possible writes
before moving to the 22 without stores.

### Round 14 — Captured bindings and missing stores

Run `ruby verification/experiments/keystone_backbone/capture_boundary.rb /tmp/backbone.r60xNv/*-src`.
Keep the round 10 demand selector and the three common premises.
Trial premise four excludes hidden rebinding of captured variables.
Use lexical depth to locate the binding scope. Reject reflective
bodies, multiple writes (including later writes) and assignments
outside earlier top-level sibling statements. A block can run after
a later overwrite, so source order alone cannot justify the earlier
value. Substitute only at selected captured rows. Propagate the
resulting bounds through the original forward edges.

Of 27 captured sites, nine trace to unmodified required positional
parameters represented by the original scanner. Ten trace to
parameters of unsupported signatures (two required positional,
three optional positional and five optional keyword). Three lack a
dominating direct assignment, three have an unresolved call as RHS,
and two refer to an outer block. No finite domain recovered. F,
capture alone and combined on 4,042 widened slots give respectively
(282,0,3760,0), (0,0,4042,0) and (282,0,3760,0). No cutoff.
Removing capture identity changes no singleton count.

All 22 separate no-store sites map to formals by syntax: 11 required
positional, six required keyword and five optional keyword. Together
with the ten unsupported captures this gives a 32-site screen for
signature-aware binding. Count sites, not distinct declarations.
Next compare omitted arguments with explicit caller values and
keep open callers unresolved. Defaults alone cannot constrain a
supplied argument. No verified gain or change to the population.

### Round 15 — Omitted and supplied arguments

Run `ruby verification/experiments/keystone_backbone/signature_boundary.rb /tmp/backbone.r60xNv/*-src`.
Use the previous 22 no-store and ten unsupported capture sites.
Keep the three common premises. Test a fourth optimistic premise
that nonempty lexical caller lists cover the relevant invocations.
This screen uses ordinary positional and named keyword syntax.
Splat, forwarding and unsupported shapes stay unknown. Omission
selects a default while explicit nil remains a supplied argument.

At 20 sites at least one needed input has no lexical caller. Only
seven of those 20 have even a name match for every input, ignoring
dispatch. Among the other 12 sites, eight have only explicit values
and four have both omission and supply. All four default expressions
are literals. One site has an explicit literal. Five sites have at
least one bounded input but zero have all inputs bounded, even with
existing forward field, parameter and direct call results. This is
a site count, not a count of declarations or call expressions.

Thus no complete input relation can be added by this screen. With
the other sites unchanged F gives (282,0,3760,0), the added relation
alone (0,0,4042,0) and both (282,0,3760,0). No cutoff. Removing caller
coverage leaves the widened counts unchanged. No verified gain.
A default cannot constrain callers passing a different value.

The local binding investigation has reached three unchanged rounds.
Move to the 61 external call sites in the round 10 ranking. Distinguish
implicit calls from explicit constant receivers and check whether
local declarations can establish a closed set of normal results.

### Round 16 — Can a successful send distinguish find outcomes?

Run `ruby verification/experiments/keystone_backbone/external_boundary.rb /tmp/backbone.r60xNv/*-src`.
Use the round 10 selector. Of 61 sites, 28 have simple constants,
nine constant paths, 21 implicit receivers, one a call and two mixed.
17 have only find, find_by, find_by! or where blockers. Eight have
all blockers covered by the narrower declared-model finder trial.

Premises 1–3 are round 1 coverage and identity, ordinary construction
and the nominal domain. Add 4, exact ordinary finder outcomes for
the matched constant and model declaration (no STI, overrides or
alternative results). Allow model or Array for find, model or nil for
find_by and model for find_by!. No scalar ID assumption. Preserve
two outside labels at every open input. Finder rules alone yield six
singletons. F rises from 282 to 289 with these rules, all forward.
Two selected fields retain exactly model and Array. A separate
scalar-only control gives 293 forward, so cannot earn credit here.

For those two fields add 5, every stored value reaches a successful
required send without replacement, and 6, ordinary Array lookup
cannot implement the missing names, including via extensions or
dynamic fallback. On 4,042 slots finder-enriched F gives 289
singletons, the Array exclusion alone zero (both outside labels
survive), and both 291 with 3751 alternatives, no empty or cutoff.
Each field has a model witness and no second label under these
premises. Removing 4 restores outside witnesses. Removing 5 allows
a stored array followed by failure. Removing 6 allows an array
handling the send. The two conditional gains are not unconditional.

Campfire's controller sets the field before ban or unban, defined in
User's included Bannable module. Writebook's controller follows its
setter with trust or distrust, with disconnect_everyone on a further
branch. All three are declared on the client. Code supports the
names but cannot guarantee success for malformed array parameters.
Do not export these types. Next rank finite result alternatives
across the full fixed population, without requiring a single blocker,
and check how often a use covers every write. Defer the two-site
subgroup as a standalone investigation.

### Round 17 — Population-wide finder and use screens

Run `ruby verification/experiments/keystone_backbone/finder_population.rb /tmp/backbone.r60xNv/*-src`.
Keep round 16's six premises and both outside labels. Extend finder
transfers to every matching external edge including mixed blockers,
with the same 4,042 slots. Use direct demands. Copy-only and all-input
backward propagation give identical aggregate gains.

| forward rules | single | finite multiple | with demands among multiple | Array or nil exclusions yielding gains |
| --- | ---: | ---: | ---: | ---: |
| original | 282 | 26 | 2 | 1 |
| finder | 290 | 39 | 8 | 7 |
| scalar finder | 299 | 30 | 4 | 3 |

The last column includes a separate hypothetical extension of premise
6 to nil. Do not credit these three nil eliminations. A cache clears
its observer before replacement, a user lookup renders a missing-user
response on nil, and a mail lookup also feeds an edit action without
a guaranteed rejecting send. Successful reads cannot rule out all
nil stores. All seven are fields. Two have one input.

For Array alone the finder baseline gives (290,0,3752,0), exclusion
alone (0,0,4042,0), and both (288,4,3748,2). Adding nil exclusion
gives (288,7,3745,2). No cutoffs. Two previously fixed slots conflict
with blanket Array exclusion. Interpret the four as independent slot
trials, never one application-wide solution. Restricting the exclusion
to the four model-or-Array sites leaves 294 singletons and no conflict.
The earlier two are included. The extra pair combines constructors
with find. One controller calls destroy! after a callback and another
calls update! or rejection methods after lookup. A callback may halt
before destroy!, so success for each possible array store remains a
premise. Removing successful use or ordinary Array rejection restores
the array alternative. Removing finder coverage restores outside
labels. Assuming scalar IDs instead moves all four into forward flow.

No unconditional gain. Defer this sub-ten screen. Next move to the
40 complex-call sites of round 10, distinguishing safe navigation,
blocks and setters before adding semantics.

### Round 18 — Complex calls and normal collection results

Run `ruby verification/experiments/keystone_backbone/block_results.rb /tmp/backbone.r60xNv/*-src`.
Use round 10's demand selector with both outside labels. Rank by
syntax, giving safe navigation priority. Of 40 sites, 24 use inline
blocks, nine pass a block argument, seven use safe navigation and
none are remaining setters. Fifteen are covered by the collection
trial. Keep safe calls open, since the receiver may be nil. Exclude
inline blocks containing break, which can return an arbitrary value,
and accept only literal symbols for block arguments.

Add one conditional premise to the three common ones: ordinary
collection dispatch and exact normal result contracts for map and
sort_by (Array), group_by and index_by (Hash). Across the fixed
graph, matched expressions number 21, three, two and five respectively.
No same-name instance definition was indexed in those applications.
This cannot rule out library overrides or lazy enumerators.

On 4,042 slots F gives (282,0,3760,0), contracts alone (0,28,4014,0)
and F with contracts (282,33,3727,0) relative to original F. All 33
are forward improvements. The 40-site stratum accounts for 15 of
them. Restricting to inline blocks gives 301 total singletons and
seven gains in the stratum. Removing contracts restores F. No newly
finite domain has multiple labels, so applying the earlier successful
send and ordinary core lookup assumptions to newly bounded slots
adds zero and creates no empty domain. No cutoff or verified gain.
This trial does not change the separate round 17 finder screen.

Next inspect the 38 dispatch blockers, testing whether the receiver
can have several known classes with distinct normal return labels
and whether downstream demands discriminate between those labels.

### Round 19 — Finite receiver dispatch

Run `ruby verification/experiments/keystone_backbone/dispatch_boundary.rb /tmp/backbone.r60xNv/*-src`.
Use the common three premises plus direct instance lookup for each
known receiver class. The sensitivity run adds ordinary finder
outcomes as in round 17. Union the normal result sets only when
every target has a finite summary. Unknown targets keep the full
domain including both outside labels. Revisit until no new rows close.

The 38 sites with dispatch as sole blocker trace to 16 field,
11 parameter and 11 result origins. Twelve have some same-name
application definition per blocked send and only one has any finite
such choice for each. Neither test establishes receiver identity.
Four have all receiver domains bounded, one with multiple labels.
Finder contracts raise these to five and two respectively. Three
sites need Array compact or present? semantics. The remaining two
involve a database or user together with nil. No complete set of
direct application summaries covers any of the five.

Across all 4,042 slots, 183 unresolved rows directly contain such
sends. Seven have bounded receivers for every unresolved send,
eight with finder contracts. Only one and two respectively have a
receiver choice. No new finite row. Dispatch links alone have no
seeds and leave 4,042 alternatives. F and combined each give
(282,0,3760,0), or (290,0,3752,0) with finder contracts. No cutoff.
No newly bounded inputs for downstream exclusion. A control with
two implementations returning an integer and nil admits conditional
selection by a required round call. Making one implementation opaque
restores ambiguity. No verified gain.

Defer this sub-ten mechanism. Round 20 should review progress and
classify the 33 absent-source sites, checking how many represent
reads with no modeled write rather than independent unknown inputs.

### Round 20 — Missing field equations and retrospective

Run `ruby verification/experiments/keystone_backbone/inherited_fields.rb /tmp/backbone.r60xNv/*-src`.
All 33 demand sites with an absent equation are fields. Preserve
the same lexical slot IDs. Add one trial premise to the common three:
the visible writes from named superclasses and included or prepended
modules cover the otherwise missing field. Resolve ancestor names
as root constants for this screen. A declaration does not establish
callback execution or rule out dynamic writes.

16 fields have one candidate source, 12 have several and five have
none. Remaining blockers for the 28 are receiver calls (10), complex
stores (3), local binding (2), external call (1) and mixed (12).
None has all sources bounded. On 4,042 widened slots F and combined
give (282,0,3760,0), ancestor links alone (0,0,4042,0). No cutoff.
Even adding the round 17 finder premise leaves zero of the 33
bounded and the forward count at 290. In particular, a controller
can inherit both a token lookup and an authentication assignment.
Treating a missing lexical equation as nil would omit both sources.

**Review of rounds 11–20.** The unconditional count remains zero
of 40. Four conditional fields survive widening individually under
the six premises in round 16. Their distinguishing feature is a
finite model-or-Array return set plus a required operation that an
ordinary Array lacks. Scalar ID assumptions would make them forward
results. Assuming successful calls across all writes is still the
weak link. Blind name matching even linked unrelated methods.
Collection contracts improved forward inference by 33 without
creating new finite choices. Keep the metric and change the next
question to whether a specific use follows every ambiguous write.

Nine of the 33 missing fields have only find calls on unresolved
receivers as candidate stores. Across all open fields with direct
rows or, when absent, ancestor rows, 25 have at least one find on
a call expression and 20 have demands. This is a syntax ceiling:
Enumerable find and unrelated implementations need not preserve
a model. Next verify relation origins, scalar versus array inputs,
and use coverage for these 20. Compare the resulting ceiling with
the remaining control-flow stratum (30) before further investigation.

### Round 21 — Rank scoped finders against control-flow expansion

Run `ruby verification/experiments/keystone_backbone/scope_ranking.rb /tmp/backbone.r60xNv/*-src`.
Keep the 4,042 lexical slots and two outside labels. Both trials
start from the original F. Do not add these screens to round 17.

1. Scoped find. Of 20 demanded fields, 14 include a matching
   constant-rooted scope and 12 have complete model-or-Array inputs.
   All 12 have a direct demand absent from ordinary Array. Eight
   depend on ancestor links. Counting distinct source fields gives
   only five. The lexical projection with all other slots unchanged
   has 282 forward singletons, zero from exclusion alone and 294
   combined, 3748 alternatives and no empty or cutoff. This is an
   optimistic per-slot ceiling. The 12 cannot be counted as 12
   independent stored values. Removing ancestor links leaves four
   lexical candidates. Removing successful use, Array exclusion,
   finder coverage or scope preservation removes the discrimination.
   Premises are the six in round 16 plus preservation of the model by
   selected scopes and coverage by ancestor writes. Campfire declares
   an active enum, Writebook declares an active scope and the book
   helper branches between published and a distinct relation. These
   support investigating the scope identities but do not prove every
   write reaches a successful use. No arbitrary Enumerable find rule.
2. Control flow. Substitute only early and rescue summaries from
   Chain::Exits, preserving unresolved targets. Assume coverage of
   normal exits in addition to the three common premises. Of 30 sites
   two become finite, both with true and false. Both demand only
   negation, valid for either label. Expanded F has 284 singletons
   population-wide, demand-only zero for this pair, and combined
   284 with 3758 alternatives. No empty or cutoff. No backward gain.

The two families fall below ten after source deduplication. The
earlier four conditional sites remain separate. Next rank the
remaining no-visible-write and memoization strata, checking for
a finite choice that can survive outside labels without duplicate
credit for inherited reads.

### Round 22 — Memoized results and missing write roots

Run `ruby verification/experiments/keystone_backbone/memo_boundary.rb /tmp/backbone.r60xNv/*-src`.
Keep the common three premises, 4,042 slots and both outside labels.
Compare two independent fourth premises.

1. Cache provenance. Every earlier truthy cache value came from the
   same initializer. Require exactly one lexical instance store and
   a literal array, literal hash or recognized ordinary constructor.
   Of 25 sites, 21 pass the sole-store screen and nine have supported
   initializers. F gives (282,0,3760,0), cache rules alone
   (0,9,4033,0) and both (282,9,3751,0) relative to original F.
   All nine are forward improvements. No newly finite multiple
   domain. Removing provenance permits a different truthy value
   before the first observed read, bypassing the initializer.
2. Ancestor write coverage as in round 20. The 22 no-visible-write
   sites depend on 13 distinct fields. Eleven fields have candidate
   ancestor writes, covering all dependencies of 18 sites. Zero
   sites have finite bounds for all such inputs. Links alone have
   no seeds, combined counts equal F. The control demonstrates how
   a field and a forwarding method can depend on one missing store.

No empty domain, cutoff or verified gain. Preserve the separate
four conditional finder results. Of 79 mixed sites in the round 10
classifier, 71 have two blocker categories, two have three, four
have four and two have five. Next rank the 71 pairs by actual
residual blockers after ordinary construction. A constructor tag
may already be resolved by F, so a mixed classification need not
require two new premises. Compare against the 18 expression sites.

### Round 23 — Residual causes after ordinary construction

Run `ruby verification/experiments/keystone_backbone/residual_pairs.rb /tmp/backbone.r60xNv/*-src`.
Preserve the round 10 selection and all 4,042 slots. Stop tracing
at an already bounded input, including recognized constructors.
Of 71 two-category sites, 57 retain two causes and 14 retain one
(eight external calls, four receivers and two dispatches). The
largest remaining pair is local binding with receiver at nine.
With ordinary finder outcomes added, 57 retain two and ten retain
one. The four newly closed domains all contain two labels. Source
review matches all four to round 17: two Array exclusions already
counted conditionally and two nullable lookups without justified
whole-field exclusion. No new credit. Keep the round 17 premises
and ablations for this comparison.

The 18 expression-only sites split into six self, four implicit it,
four case, three constant reads and one numbered match reference.
No individual syntax or residual pair reaches ten. As a population
control, assume self has exactly its lexical instance owner, skipping
methods with blocks or lambdas. This fourth premise fails for an
inherited method returning a subclass instance. On widened slots F
gives (282,0,3760,0), self alone (0,8,4034,0) and combined
(282,8,3752,0) relative to F. All eight gains are forward-only.
No newly finite multiple domains, empty domains or cutoffs.
Removing exact owner identity leaves F. No verified gain.

Next check the 14 complex-store sites. Rank compound assignment,
destructuring and memoized writes, keeping initial state alternatives
and comparing with the earlier memoized result trial.

### Round 24 — Complex stores and initial states

Run `ruby verification/experiments/keystone_backbone/store_boundary.rb /tmp/backbone.r60xNv/*-src`.
Keep the three common premises and both outside labels. Use Ruby
parallel assignment positions for matching explicit lists of equal
length without splats. Follow only depth-zero unmodified formals.
Retain the entire entry domain if incoming values are unknown.
A single call on the right may destructure via to_ary and is left
open. This differs from round 22's analysis of the result of ||=.
Its field may still be observed before the first assignment.

The 14 demanded sites comprise 11 multi-write targets, two ||= stores
and one operator-update field. Nine multi-write sites map directly
to initializer parameters (six required keywords). All nine retain
both outside alternatives. The other two receive call results.
An integer reset does not constrain an unknown arithmetic operand
to preserve the integer label. Neither memoized RHS satisfies the
literal or constructor screen. Across the population, 14 fields have
only matched parameter stores, zero have all parameters bounded.
These 14 are a separate count from the demanded stratum.

The copy links alone permit all labels. F and combined both give
(282,0,3760,0) on 4,042 slots, links alone (0,0,4042,0). No cutoff.
Even removing the initial-state alternative cannot exclude unknown
parameter labels. No gain, and no change to the four conditional
finder sites.

The remaining single-category argument-shape stratum has seven
sites, below threshold. The isolated screens mostly produced
forward facts or kept one opaque input. Next rank combinations by
the number of distinct slots newly bounded only when both forward
rules apply. Start with finder, collection and cache transfers.
Test whether these create new finite multiple domains on which a
use requirement can discriminate. Keep prior finder gains separate.

### Round 25 — Do forward rules expose new choices together?

Run `ruby verification/experiments/keystone_backbone/combined_transfers.rb /tmp/backbone.r60xNv/*-src`.
Reuse the exact finder, collection and memoization screens from
rounds 17, 18 and 22. Keep the three common premises and add one
per enabled transfer. The motivation is to bound mixed-input slots
that would still admit outside labels under either rule alone.

| rules | forward fixed | finite multiple | finite only with every listed rule |
| --- | ---: | ---: | ---: |
| none | 282 | 26 | — |
| collection | 315 | 26 | 33 |
| finder | 290 | 39 | 21 |
| cache | 291 | 26 | 9 |
| collection and cache | 324 | 26 | 0 |
| finder and collection | 323 | 39 | 0 |
| finder and cache | 299 | 39 | 0 |
| all | 332 | 39 | 0 |

With all three rules, eight of 39 finite choices have direct demands.
Add successful use and ordinary Array rejection as in round 17.
Across 4,042 widened slots enriched F gives (332,0,3710,0),
Array exclusion alone (0,0,4042,0), and blanket application
(330,4,3706,2). No cutoff. The same two conflicts preclude a global
solution. No new finite choice relative to finder alone. Restrict
the four previous conditional results to their separate slot trials.

As a separate extension recognize finder and collection results
inside eligible cache initializers. This adds one forward singleton
and no new choice. The control with a finder on one arm and map on
the other demonstrates a genuine joint-only bound, absent here.

After three unchanged rounds, retire this combination. The leading
gap is proof that a value reaches a required use. Next rank explicit
failure guards and successful uses after assignment by the number
of distinct slots they cover, separating failure before storage from
failure after storage. Count forward-only narrowing separately.

### Round 26 — Does a rejecting use follow every store?

Run `ruby verification/experiments/keystone_backbone/store_use.rb /tmp/backbone.r60xNv/*-src`.
Use the round 17 finder baseline (four premises). Of 575 lexical
fields, 488 remain open or multi-valued. 419 have observed writes
in unique instance bodies, including 14 finite choices. Count each
field once per screen. Textual order is an upper screen only.
Prior and later failures can be on other branches, and syntax
inside a RHS can include a deferred block.

| syntax in the same method | some store | every store | every store and finite choice |
| --- | ---: | ---: | ---: |
| later direct non-safe send | 78 | 53 | 1 |
| first receiver in next sibling statement | 40 | 25 | 1 |
| same, no arguments or block | 27 | 22 | 1 |
| same, method missing on nil | 21 | 17 | 0 |
| same, method missing on Array | 18 | 14 | 0 |
| bare raise or fail after store | 21 | 16 | 0 |
| bare raise or fail before assignment | 19 | 7 | 0 |
| bare raise or fail inside assignment | 2 | 2 | 0 |

With the two extra successful-use and ordinary lookup premises,
restrict Array or nil exclusions to the corresponding every-store
screens. On 4,042 widened slots F and combined give (290,0,3752,0),
exclusions alone (0,0,4042,0). Outside labels survive at every
eligible field. No cutoff. The sole finite choice with immediate
argument-free use is tested by nil?, which accepts nil.

Of the four earlier conditional Array cases, two have a later send
for some store. Only one has adjacent sends after all ambiguous
finder writes. Both of its calls evaluate arguments, including a
parameter requirement that may fail after storage and before dispatch.
Zero have argument-free adjacency for every ambiguous write. This
leaves the earlier four hypothetical and zero verified. A failed
RHS can prevent storage, while a later exception cannot undo it.

Next examine the 53 later-send sites for intervening branches,
overwrites and argument effects. Rank the sources of their open
domains to identify what would enable the 14 Array exclusions.
