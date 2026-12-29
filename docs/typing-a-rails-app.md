# Add types to a Rails app with a coding agent

Use this procedure when a Rails app already [runs sigfactory](../README.md#quick-start).
Full regeneration can take time on large apps. The [official measurements](metrics.md)
do not yet time `rbs` separately. Save full runs for the baseline, a batch
of edits and the final comparison after fixing leaks.
Aim to leave the next maintainer as few signatures and assumptions to check as possible.

For a first pass over the whole application, follow [the Rails typing skill](../.agents/skills/sigfactory-type-app/SKILL.md).
Use the steps below to investigate the remaining gaps.

### Applying the procedure to a plain Ruby gem

Run `bundle exec sigfactory init` to create a Steepfile if the gem has none.
Review its targets before measuring. In a gem that uses only `lib/`, the
`check_tests` and `check_scripts` switches cannot extend a target that checks
`app/`. Add an explicit `check` path for each Rake task the checker should
read, such as `check "lib/tasks/example.rake"`. A directory check like
`check "lib"` finds Ruby files ending in `.rb`. Include `test/` or `spec/`
in an appropriate Steepfile target when you want static checks of test code.

Save the output of `sigfactory check --no-baseline --json` for the first
measurement. `init` records existing diagnostics in the baseline, so a
subsequent plain `check` reports only the differences. In a gem that
conditionally uses Rails, an unknown Rails constant can lead to further
diagnostics about its macros. Check which dependency signatures the target
loads before adding handwritten types for the gem.

The `types.total` denominator counts method results, method parameters,
and instance variables. The default counts cover `.rb` files in the measured
folders. Pass a Rake task's path to `sigfactory stats --json` to get its
place counts. A gem with only constants and Rake task blocks can have zero
counted places. Report its coverage as unavailable and list any handwritten
constant types separately.

### Typing procedure

1. **Make a repeatable copy.** Pin the app revision, Ruby, lockfile,
   sigfactory revision and checker.
   Boot in the test environment. Use a disposable offline
   environment with no secrets and prefetch the locked dependencies first.
   Run `bundle exec sigfactory allow` once in the copy, or set
   `SIGFACTORY_ALLOW_BOOT=1` in the container.
   Keep temporary gem caches and extra source checkouts outside the app.
   Bundler can copy a local dependency's source into the project, where
   sigfactory may read its Ruby files as part of the app.
   Run the app's tests with a fixed seed and save the names of any failing tests.
2. **Record what sigfactory can derive.** Enable
   `Sigfactory.infer_types = true` in `config/sigfactory.rb`. Run
   `bundle exec sigfactory rbs`, then `bundle exec sigfactory check`.
   Save the diagnostics, generated signatures and output of
   `bundle exec sigfactory stats --json`. For results, parameters and
   instance variables together, count `types.total - types.untyped` typed
   places out of `types.total`. The separate `type_coverage` field counts
   methods by their return types.
   Check `.sigfactory/results.json` for paths into temporary
   copies of dependencies. If they appear, rebuild the baseline in a clean
   copy with the same lockfile. Keep all source files shipped with the app.
   Start each comparison from a copy of this baseline,
   including the entire generated signature directory. Handwritten signatures
   may refer to interfaces in `sig/sigfactory/_needs.rbs`.
   If you also run `bundle exec sigfactory checked DIR` for a rename tool,
   keep `DIR/Steepfile` in the output directory. Replacing the app's
   `Steepfile` with it can widen the next run's scope and change generated
   signatures even when the Ruby code stays the same.
3. **Choose a group of related missing types.**
   [Read all remaining places by file](typing-list.md) or run `bundle exec sigfactory untyped --lines`.
   Start with a line that affects several callers. Read the implementation,
   callers, defaults and rescue paths. Check unsaved records and omitted
   blocks. A test can disprove a type, but it cannot tell you all the values
   a method accepts.
4. Before editing, [save a draft check](#check-a-draft-without-regenerating).
   **State the smallest fact you need.** Prefer an existing conversion or
   validation at the input boundary. If the fact belongs in RBS, put it in
   `sig/hand/` and leave `sig/sigfactory/` to the generator. If callers only
   need a few operations, consider an interface. Leave the place untyped
   when you cannot justify a useful signature.

   For example, the [shop's money type](../test/fixture/shop/app/models/money.rb)
   accepts an integer or an existing amount in its cast method. Other inputs
   fall through to nil. A signature for this method must allow that result.

   ```rbs
   class Money::Type
     def cast: (top value) -> ::Money?
   end
   ```

   Here every input is allowed because the method handles unmatched values.
   An integer-only parameter would exclude a call with an existing amount.

   `top` answers no method, so a body that calls `is_a?` or `to_s` on the value
   refuses it. Do not write `Object` in its place to mean any value: an object
   of a class below `BasicObject`, such as a `SimpleDelegator`, is not an
   `Object`. Name the methods the body calls in an interface of your own, or
   leave the value `untyped`.
5. **Check the batch.**
   Have the agent write related declarations together. Repeat the draft check
   against the same generated signatures as you revise them. A clean diff
   can miss a bad type. Run `bundle exec sigfactory rbs` and
   `bundle exec sigfactory check` on the batch before checking for leaks.

   **Check what each type depends on.** Run `bundle exec sigfactory assumed`.
   Its “writer alone” count flags handwritten types where the checker
   found an untyped value or saw no value it could confirm.
   Even if that count is zero, run `bundle exec sigfactory assumed --leaks --json`.
   A rule can still leave a type open. For each assumption,
   record which value would break it and where to verify it. A row marked
   `unread` is still open. Even with no rows, a signature can depend on
   other signatures. A class check on an array says nothing about later
   writes to its elements. Use [`bundle exec sigfactory assumed --roots`](premise-roots.md)
   to find assumptions shared by several signatures.
6. **Compare the copies.** Regenerate, check and rerun the same tests.
   Compare the types at each place and the failing test names. Separate
   handwritten types from derived ones. If an unrelated type disappears,
   halve the edits and repeat until you isolate the cause. Keep a guard only
   when the app should reject the values it excludes. Remove any handwritten
   type the checker can now derive without it.

## Check a draft without regenerating

With a sigfactory checkout matching the app's bundle, run the following
from the app root. Use a private temporary directory outside the app.
Keep the Ruby sources, generated signatures and Steepfile fixed between
runs. Save the entire signature tree before editing.

```sh
tool=/path/to/sigfactory/bin/check-hand
work=$(mktemp -d)
cp -R sig "$work/before"
# Write or revise declarations in sig/hand/.
bundle exec ruby "$tool" --since-sig "$work/before"
```

Read the summary on stderr. Exit 1 means new diagnostics. Without
`--since-sig`, exit 1 includes existing diagnostics. Exit 2 means the
comparison failed. Exit 3 can mean a direct loss of a typed slot, missing
evidence or a value to review. Evidence and review notes cover all
handwritten declarations, including aliases and overloads.
A `self?.` declaration covers both the class and instance method. Check
that the report has evidence for each side.
If a run fails to load the project or
parse RBS, fix that before comparing the reports. A plain
`sigfactory check --frozen` can recompute the rounds when the draft changes.

The tool reads standard library names saved by the last boot. Check that
the Steepfile covers all intended source folders. A file outside the
target supplies no caller evidence.

The tool uses scarp when available, otherwise Steep. It copies signatures
into a temporary directory and removes generated definitions of the same
methods and instance variables there. This avoids duplicate definitions.
For a handwritten constant, regenerate in a copy to check the resulting
signature tree. A draft check can report a duplicate generated constant,
and a clean regenerated check can still leave the constant without
assignment evidence. See [handwritten constants in draft checks](open-questions/handwritten-constants-in-draft-checks.md).

It checks the Ruby files in the Steepfile together so a caller in another
file can reveal a bad argument. It also lists handwritten types for which
a value was untyped or no value could be followed.

A clean draft cannot establish a type. The checker trusts the saved
signatures, including results that may change after regeneration. It can
miss dynamic calls and calls on untyped receivers. It does not boot Rails,
apply the full set of sigfactory checks, or measure gains. Finish with
`sigfactory rbs`, `sigfactory check`, `sigfactory assumed --leaks --json`,
the coverage comparison and the app's tests.
