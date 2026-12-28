# Field notes

## Find where the time goes

Start from a number, not from a guess.

- CI: list the jobs of a run with their times.

  ~~~sh
  gh api repos/meganemura/sigfactory/actions/runs/RUN_ID/jobs \
    --jq '.jobs[] | [.name, .started_at, .completed_at] | @tsv'
  ~~~

  `.github/workflows/ci.yml` has the jobs: `changes`, `test` (six shards for each Ruby), `collection`, `types`, `scarp`, `probes` (twenty shards), `verified`, and `CI passed`, which waits for all of them. The longest job sets the wait. On a pull request `changes` chooses the jobs from the changed files, the tests run on the newest Ruby alone, and `collection` does not run; a push to `main` runs what was left out. The rules name what is known not to matter, so a file they do not know runs the probes. When you let one more path skip them, follow what `bin/probe` loads first: it reads `test/test_helper.rb` and `test/shop_facts.rb`.
- The test suite: `bundle exec bin/test` keeps each test's time in `tmp/test-times.json`. Sort it to see the slowest tests.

  ~~~sh
  ruby -rjson -e 'JSON.parse(File.read("tmp/test-times.json")).sort_by { -_2 }.first(20).each { puts "%7.2f  %s" % [_2, _1] }'
  ~~~

  CI has no earlier run on its machines and deals by `test/times.json`, the tests of a second or more. When its shards end far apart, write that file again from a whole run on one machine:

  ~~~sh
  ruby -rjson -e 'File.write("test/times.json", JSON.pretty_generate(JSON.parse(File.read("tmp/test-times.json")).select { _2 >= 1 }.transform_values { _1.round(1) }) + "\n")'
  ~~~

  Most of the time goes to booting the shop fixture and to the type checker. A test that boots a copy of the shop costs seconds; a pure test costs milliseconds.
- `sigfactory rbs` on an app: the run has stages (the facts boot, the rounds of types from bodies, the checked files). Time each before you choose one. On a large app the rounds take most of the time.
- The probes job: `bin/probe` keeps each row in a cache keyed by the trees of `lib/`, `exe/`, the lock, and the text of `bin/probe`. A change to `bin/probe` itself makes every row cold. The Reviews workflow saves the rows of each push to main, and a pull request reads them for its base side. CI runs with `--new-holes`: a case that holds on the change cannot fail the job, so its base is read from the kept rows and never run, and only a hole here runs there too. Reviews reads both sides in full, from the rows that the pull request's own CI kept as artifacts under the code's name, and runs only the ones it does not find there. Before, two or three pushes close together held 36 machines for 20 minutes each, and the pull requests waited in the queue: look at the runs that are open before you make a job shorter. Read the log of the cache steps too: a cache that is refused only prints a warning, and once no row was saved for days (`Relative pathing '.' and '..' is not allowed`).

## Reproduce the slow run here

A number from another machine is a hint. Reproduce it before you change code.

- To time `sigfactory rbs` on an app without its boot, take a copy of the app after `.sigfactory/facts.json` is written. The facts stay cached while their inputs do not change, so the run starts at the rounds. Run it from the copy with sigfactory's own bundle:

  ~~~sh
  BUNDLE_GEMFILE=/path/to/sigfactory/Gemfile RAILS_ENV=test \
    bundle exec ruby -I/path/to/sigfactory/lib /path/to/sigfactory/exe/sigfactory rbs
  ~~~

  Use the Ruby the app pins. Keep a copy of `sig/sigfactory/` and `.sigfactory/results.json` from the first run to compare with later.
- Time with several runs, and compare the median. `hyperfine` does this when it is installed; else run the command three times with `time`.

## Profile

Use vernier for wall time in Ruby. It is not in the Gemfile, so install it outside the bundle and leave `Gemfile.lock` as it is:

~~~sh
GEM_HOME=/tmp/vernier-gems gem install vernier
cat > /tmp/vernier_hook.rb <<'RUBY'
$LOAD_PATH.unshift(*Dir["/tmp/vernier-gems/gems/vernier-*/lib"])
require "vernier"
Vernier.start_profile(out: "/tmp/profile.json")
at_exit { Vernier.stop_profile }
RUBY
RUBYOPT="-r/tmp/vernier_hook.rb" bundle exec ruby -Ilib exe/sigfactory rbs
~~~

The output is a Firefox profiler JSON. Open it in the profiler, or sum the self time by function from its `stackTable` and `samples` with a short Ruby script. Install vernier once for each Ruby you profile, since it has a native part.

### Measure signature generation

- **First run.** Concurrent work can look like a regression before the changed code even runs.
  Use fresh copies without facts, results or generated RBS. Run alone and time startup, rounds and final checks separately.
  On four CPUs one baseline took 2,330 s under load and 1,530 s alone (381, 583 and 565 s by phase).

- **Forking a scan.** Child CPU time includes concurrent work. Adding it to wall time overstates the cost.
  Toggle only the worker count. Compare elapsed time, peak process-tree PSS, exit status, streams, RBS and `results.json`.
  In one paired run, four workers slowed nine final `held_code` scans from 207 to 295 s with identical output.

- **Sharing gem work.** Matching versions leave app-specific reopenings and ancestors unchecked.
  Time independent file reads and parsing first. Count the longest worker per parallel section only once.
  These operations accounted for an estimated 9.53 of 353.80 s before inference, too little to justify a shared cache here.

- **Seeding inference.** Convergence can preserve stale types through mutual recursion.
  Test a pair that loses its only concrete return and a union that narrows. Compare every result with a fresh start.
  Both runs stabilized in two rounds, yet starting with previous types changed three of five results.

- **Skipping calls.** Scarp's selected declarations omit dependencies such as failed lookups.
  Replay all rounds, compare changed answers with the proposed work set and reject any miss, even after a stable round.
  Across 18 rounds direct matches missed 1,246 of 1,631 changes. Rechecking 85.5% of calls still missed three.

## Change the code

Shapes that gave real gains before:

- A lookup that scans every namespace or every file for each question, which grows with the square of the app. Build an index once and read it.
- Work done for every item when only some need it, such as a digest of every method body. Compute it on the first read.
- The same file parsed or the same path resolved many times in a run. Keep the result for the run.
- A child process run again with the same inputs, such as the type checker inside one round. Reuse its answer while a digest of all its inputs is the same.
- Check for duplicate application reads before and after facts are available.
- Memoize Reflect.library_calls only while all library texts remain unchanged.
- A writer or builder constructed from the same facts, declarations, outlines, and contracts on every round of `settle` (`Signatures::Writer#files_for` reuses one `Writer` across rounds and reuses round 0's `writer.files` directly, cutting `sigfactory rbs` on the shop fixture from 1.98s to 1.67s).
- Work dealt out ahead by times that are a day old. One process of a machine had 640 s of tests and another 430 s. The processes now take the next test from one queue, the slow ones first (`test/spread.rb`), and only the split between machines needs the times.
- Tests that one machine runs in a row. `bin/test --shard=I/N` splits them over N machines, and the times file deals the slow ones out first. On one machine, do not run the shards one after the other: a shard that passes adds its times to `tmp/test-times.json`, so the next one deals other hands and some tests run in none. Run `bin/test` with no shard there, and add up the runs of every summary.

- Many short commands that each load the same code. Load it once and fork a process for each (`Server` in `bin/probe`, `Shop.sigfactory` in the tests): loading was 1.2 s of the 1.5 s of `sigfactory rbs` on a project of one file.
- Threads that take items which wait on one lock, as the cases of one shop did. Hand such a group to one thread, and deal the long groups first.
- Index library definitions once per source set instead of scanning all files for each name.
- A per-file checker cache must include configuration and dependencies as well as file content.
- Invalidate library answers when source or load paths change, even with an unchanged lock.

- Measure the cost of rebuilding search patterns for application method names. Preserve exact match semantics.
- A probe or a test that starts from a copy of the shop with a switch of `config/sigfactory.rb` changed reads the app twice. Start from a copy whose facts were read with the switch on (`ready_shop` in `bin/probe`).
- Share Signatures::Writer only for identical inputs within a check.
- Measure repeated validation separately. Preserve all required validation and compare every diagnostic.
- A question whose inputs did not change, asked after `reread`. `reread` says that the signatures may have changed, and the key of a run says whether they did: the last document answers where it is the same (2 of 11 runs of scarp on the shop).
- Declarations.kept can reuse parsed signatures until their texts change.
- Reuse the last round’s answer only when the final decisions and inputs still match.
- Trees.of keys by String identity. Measure parse counts as well as unique file counts.
- Cache Signatures::Writer#own_methods per class for the duration of a call.
- Include dynamically defined methods when testing the cost of dispatch analysis.
- What a rule says of one file, worked out again for each set of files that holds it. `Trees.once` keeps it with the tree: `Redefined.analyze` runs 14 times on nearly the same files before the first round.
- Project#own_text and GenericTails.rewrite can defeat tree reuse by allocating an identical String.

- A search that a new rule brought back. In one day `rbs` on the shop grew by 18%: `who_runs` searched all the booted app's answers for each call of 1,000 new contract members (3.2 s), `held_lines` made a writer of its own for each question (5 s), and `Compiled` took 330,000 words out of the gems' compiled files to look up 82 (2.4 s). An index, `Signatures.reading`, and a search for the 82 took them back. To find such a growth, profile the same app on both commits, and sort the methods by the seconds they gained.
- `Signatures.guards` rebuilt `Signatures::Writer` on every call (4 times per Shop `rbs` run with the same inputs), and `Signatures.reading` compared `outlines` by `equal?` only, missing 4 times when an equal `Array` was passed anew. Memoizing `Signatures.guards` and comparing `outlines` by `equal? || ==` cut Shop `rbs` CPU time by 1.16 s (-2.3%, 50.11 s to 48.95 s in 4-way ABBA).
- More machines for the probes. One is ready in 45 seconds, so 20 in place of 12 split the same 270 minutes of a round for about 6 minutes more. In the pull requests of the day after, a round took 27 to 31 minutes, and up to 50 where several ran at once: the cases had grown to 410 minutes. The jobs of all rounds share one limit (38 ran side by side at most, 2026-12-25), so a round has to stay below it.

Measured and dropped (2026-12-25), so do not try them again without a new reason:

- Probe cases forked from a process that did a whole run already: 1.5% less processor time. What every case shares is at most a fifth of a run (the app's boot 13 s, the libraries' signatures 3.5 s, parsing 1.7 s, of 66 s).
- Only the cases whose code a change touches: 21 of 22 merges changed a method that every run on the shop executes.
- Stopping the probes when another job is red, or running them only on a last round: 45% of their minutes went to heads that were replaced, but 7 of 41 such rounds had red probes too, and a last round runs the tests again.
- An index of the texts' writes built on demand (all of them are asked for in the end), and one environment of the libraries' signatures for three readers (1 s at most).
- Replacing `Dir.glob` in `ScarpProject#checked_inputs` with `files_of(@steep)` and skipping `File.read` via `@read_texts`: +0.36 s (+0.9%) in 4-way ABBA on the shop (2026-12-26).

- Measure one change at a time. Alternate baseline and candidate runs on isolated Shop copies with equal resources.

## Traps

- A profile taken by a thread that wakes in the process shows waits and file reads far too large, since the thread gets its turn when Ruby gives the lock away. Reading 77 MB of gems takes 0.2 s, not the third of the run that such a profile gave. Use vernier.
- To time what sigfactory does with the libraries of an app that you may not run, unpack the gems of its lock as text (`bin/gem-src`) and call the method of `Reflect` on them.
- A cache whose values reach their own key never lets go, `ObjectSpace::WeakMap` or not: a Prism tree holds the string it was parsed from, and `dup` of a frozen string shares its bytes with it. Parse a copy (`Trees.of`).
- Track retained rounds as well as cache size. Evict superseded declaration texts.
- Measure CPU and peak memory together before forcing garbage collection.
- A `Data` instance is frozen. A memo on one needs a holder made outside it.
- A cache of many small files on a network folder is slow and can hit the folder's file limit. Keep such caches on the local disk, as `bin/probe` does by default (`~/.cache/sigfactory/probe`).
- A PR's CI runs on the merge with its base. A speed number from your branch alone can differ from what CI shows after a rebase.
- A slowdown with no known cause: time `check` at the merges between a fast version and a slow one, each in a worktree of its own with a copy of the app, before you profile. The counts of what a run handles (contracted methods, namespaces, files) at both ends name the list that a profile shows being searched.
- Recreate a suspected bottleneck with invented code in Shop.
- Fewer findings can take longer when a successful comparison has to visit every method.
- Of the probes' time, about 80% is the 700 files that change the shop: each is one whole `sigfactory rbs` with a boot, 58 s of processor time on 4 cores (37 s sigfactory itself, 11 to 14 s scarp, 10 s the boot), where a plain case takes 1 s. Reading the bodies of gems took a probes machine from 15 to 22 minutes. Tried on such a run, with no gain: a whole run in the server first, so that its children start with every text parsed; YJIT; other limits for the garbage collector. No step holds more than a sixth of it, so look for work that a run does twice.
- An app where a rule drops nothing proves nothing about the rule. To test that a faster path gives the same answers, compare it with the slow path on a file of small cases that give each answer (`test/other_overloads_test.rb`).
- When reusing `Signatures::Writer` across rounds (`files_for`), clear `@models`: `Model` memoizes its rendered `@parts`, which include method return types from `@results`, so keeping `@models` across decisions hands back stale model signatures.
- vernier hangs in a process that forks, as the read of the booted app does. Put `Process.clock_gettime` around the methods of `Reflect` from a file loaded with `RUBYOPT=-r` there, and use vernier for `exe/sigfactory` alone.

- A parsed text kept for several readers: hand out a copy of the lists. A reader that takes rows out of its list (`queue.shift`) empties the kept one, and types were lost without an error. Compare the rows of a few hundred probes before and after a change of `bin/probe`.

- A regular expression that finds declarations by their keyword can take a word of the comment above for the keyword and pass over the real one. Compare the lazy reader with the eager one on every method of the libraries (16,665 on the shop): that showed 491 wrong answers no test had.
- `actions/download-artifact` with `merge-multiple` writes the artifacts side by side. Files of one name in two of them can end up as a mix of both. Download to a folder each and copy them in turn.
- What a child of `SideBySide` remembers dies with it. `ClassesAbove` kept what it had looked up in the process, a cache was held to that record, and what the children had looked up was gone: the facts were the same, while the next boot could have taken stale answers. Compare `.sigfactory/cache/` of both runs too, not only the output.


- Before caching final checks, compare the inputs to each pass. Identical notes can hide changes to assignments and branch conditions.
  In nine passes only five repeated all measured inputs. Reducing `Guarded.notes` calls from 18 to 4 left regeneration’s final stage at 170 seconds.
- Before caching rendered signatures, time each declaration and compare its bytes with the previous round. Sum the time for identical declarations.
  Of 45 seconds spent rendering during a 549-second run, at most 31 seconds could be saved by skipping identical declarations.

- For regeneration, keep each fresh run’s own generated files and add the same saved handwritten RBS to every copy.
  Run baseline then candidate, then reverse the order. Compare each phase separately, including stdout and exit status.
  On one app the baseline alone varied by 38 seconds, more than the 7–12 seconds saved on the first generation.

## Prove the results did not change

1. Compare the output of the reproduced run before and after the change: `diff -r` of `sig/sigfactory/`, and `diff -u` of `.sigfactory/results.json` (only the top-level `"key"` line changes when `lib/` changes, because `results_key` hashes `lib/sigfactory/`; every method, variable, and parameter entry must stay identical).
2. Run the whole suite once: `bundle exec bin/test`.
3. Run `bundle exec rbs-inline --output=sig/generated lib` and `bundle exec steep check`, and commit the regenerated `sig/generated/` with the change.

## Hand it on

- One purpose for each pull request. Give the number before and after, the command, the Ruby, and the machine (cores and memory).
- A speed-up a gem user can notice, such as a faster `sigfactory rbs`, adds a file under `changelog/unreleased/`. A change to CI alone adds none. `changelog/README.md` has the form.
- A change that adds a cache in `lib/` lists every input its key reads, so a reviewer can check that nothing is left out.
