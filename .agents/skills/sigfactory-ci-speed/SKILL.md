---
name: sigfactory-ci-speed
description: Make sigfactory's CI, its test suite, or a sigfactory command such as `sigfactory rbs` faster while every result stays the same. Use when CI or a measurement is slow, when choosing the next speed-up, or when profiling a slow run.
---

# Make sigfactory faster with the same results

Work from the sigfactory root. Read [the repository instructions](../../../AGENTS.md) first: its rules on `lib/`, the generated signatures, and the changelog apply to every change here.

## The goal and its limits

- Speed comes from the code and the tests doing less work. Keep every supported Ruby in the matrix, every test, and every check. Do not skip, shorten, or weaken a test to save time.
- A speed-up changes no output. The signatures, `results.json`, the diagnostics, and the test results stay byte for byte the same.
- A cache inside `lib/` can hand back a stale answer. Key it on every input of the work it replaces, name those inputs in the pull request, and ask for a soundness review of the key.

## 1. Find where the time goes

Start from a number, not from a guess.

- CI: list the jobs of a run with their times.

  ~~~sh
  gh api repos/meganemura/sigfactory/actions/runs/RUN_ID/jobs \
    --jq '.jobs[] | [.name, .started_at, .completed_at] | @tsv'
  ~~~

  `.github/workflows/ci.yml` has the jobs: `changes`, `test` (six shards for each Ruby), `collection`, `types`, `scarp`, `probes` (twenty shards), and `CI passed`, which waits for all of them. The longest job sets the wait.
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

## 2. Reproduce the slow run here

A number from another machine is a hint. Reproduce it before you change code.

- To time `sigfactory rbs` on an app without its boot, take a copy of the app after `.sigfactory/facts.json` is written. The facts stay cached while their inputs do not change, so the run starts at the rounds. Run it from the copy with sigfactory's own bundle:

  ~~~sh
  BUNDLE_GEMFILE=/path/to/sigfactory/Gemfile RAILS_ENV=test \
    bundle exec ruby -I/path/to/sigfactory/lib /path/to/sigfactory/exe/sigfactory rbs
  ~~~

  Use the Ruby the app pins. Keep a copy of `sig/sigfactory/` and `.sigfactory/results.json` from the first run to compare with later.
- Time with several runs, and compare the median. `hyperfine` does this when it is installed; else run the command three times with `time`.

## 3. Profile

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

## 4. Change the code

Shapes that gave real gains before:

- A lookup that scans every namespace or every file for each question, which grows with the square of the app. Build an index once and read it.
- Work done for every item when only some need it, such as a digest of every method body. Compute it on the first read.
- The same file parsed or the same path resolved many times in a run. Keep the result for the run.
- A child process run again with the same inputs, such as the type checker inside one round. Reuse its answer while a digest of all its inputs is the same.
- A read of the app whose facts another read replaces. With no facts on disk the app is read twice, and the first read (`brief` in `Workspace#reflect`) leaves out what only the second one uses: `sigfactory facts` on the shop went from about 24 s to 17 s.
- An answer from the texts of all the gems, worked out on each read. `Reflect.library_calls` took 14 to 19 s of a 26 s read as soon as the app had one `public_send(name)`; kept in `LibraryCache`, the next read took 13 s.
- A writer or builder constructed from the same facts, declarations, outlines, and contracts on every round of `settle` (`Signatures::Writer#files_for` reuses one `Writer` across rounds and reuses round 0's `writer.files` directly, cutting `sigfactory rbs` on the shop fixture from 1.98s to 1.67s).
- Work dealt out ahead by times that are a day old. One process of a machine had 640 s of tests and another 430 s. The processes now take the next test from one queue, the slow ones first (`test/spread.rb`), and only the split between machines needs the times.
- Tests that one machine runs in a row. `bin/test --shard=I/N` splits them over N machines, and the times file deals the slow ones out first. On one machine, do not run the shards one after the other: a shard that passes adds its times to `tmp/test-times.json`, so the next one deals other hands and some tests run in none. Run `bin/test` with no shard there, and add up the runs of every summary.

- Many short commands that each load the same code. Load it once and fork a process for each (`Server` in `bin/probe`, `Shop.sigfactory` in the tests): loading was 1.2 s of the 1.5 s of `sigfactory rbs` on a project of one file.
- Threads that take items which wait on one lock, as the cases of one shop did. Hand such a group to one thread, and deal the long groups first.
- The texts of the libraries, about 13,000 files on a large app, asked one name at a time. `library_runs` took a second for each 30 methods of the app until it cut each text into words once, and what the texts say whatever is asked (`LibraryCalls.shared`) is kept in LibraryCache. What is left has no hot place, so `SideBySide` reads the files on every processor. On the gems of a large app `library_calls` went from about 90 s to 30 s.
- An answer a checker gave for one file, asked again on every run. Keep it per file under `.sigfactory/cache/` (`KeptRefusals`), with a key of everything the answer reads, and give the checker only the part of the file the question is about (`AskedDefs`). On Lobsters what `check` asks Steep went from 21 s to 13 s, and to none in the next runs. Half of the 13 s is Steep reading the signatures, whatever the question.
- An answer about the source of the libraries, which an app's own changes leave as it is (`LibraryCache`). On a copy of the shop, one read of the booted app went from 12.8 s to 5.9 s with it. Keep only what the texts alone say, and ask the process again for the rest. `Shop.copy` hands the kept file on, so the tests and the probes gain too.

- A search of every library file for the names of the app's methods, with a pattern that collects each word first. `String#include?` over the raw bytes is many times faster than a pattern: asked first, it cut the search from 7.5 s to 2.5 s, and kept by method in `.sigfactory/cache/libraries.json` it is 0.4 s.
- A probe or a test that starts from a copy of the shop with a switch of `config/sigfactory.rb` changed reads the app twice. Start from a copy whose facts were read with the switch on (`ready_shop` in `bin/probe`).
- One `Signatures::Writer` for each question of `check`. `Signatures.reading` hands the same one back while it is given the very same objects, and `DeclaredOverloads` parses a signature file once a call names a class in it: `check` on the shop fixture went from 7.5 s to 6.4 s.
- A part of a checker's run that nobody reads. The rounds use what scarp says of the Ruby files, and the check of 1,400 signature files (`--validate=skip` leaves it out) was half of each run on Campfire: 6.4 s to 3.2 s, about 20 times. `SCARP_TIMING=1` prints when each worker of scarp is done, and one that ends long after the others names such a part.
- A question whose inputs did not change, asked after `reread`. `reread` says that the signatures may have changed, and the key of a run says whether they did: the last document answers where it is the same (2 of 11 runs of scarp on the shop).
- The same signature texts parsed for one question after another (`Declarations.kept`), and the members of the contracts related anew in every round of `contracted` (`Contracts.leaning`). With the two runs of scarp, `rbs` with types from bodies went from 31.4 s to 26.1 s on the shop.
- The checks after the rounds (interfaces, answers, blocks), about 400 s of 995 s on Campfire. Each step began by asking what a check says of the decisions the step before had just checked, so the last answer is kept (3 of 13 pairs of checks). The two checks of a pair run side by side, since one run of scarp uses about one core. The project that asks Steep about the other overloads stays, and is given only the signature files that changed: 1.3 s in place of 4.5 s a question.
- The same texts parsed by one rule after another. Before the first round on Campfire `Prism.parse` ran 140,232 times on 9,560 texts, and `Trees.of` keeps the tree by the String object. With the ancestors that a writer looks up (`ancestors_of`) and the sets that `Redefined.read` keeps, the time to the first round went from 225 s to 183 s. On the shop the parsing was 2% of a run, so a large app shows what a small one hides.
- A question about a class and the classes around it, asked again for each of its methods (`Signatures::Writer#own_methods`, 45% of a run on an app with many classes). Keep the answer per class for the time of the call: 4.6 s to 1.7 s on Campfire.
- An app where any call may define a method, as one with `mailer.send(name, self, *args)`: each of its calls is then a definition with no name (27,175 in place of 1,304 on Campfire), and a rule that takes the first one for each name reads them all. A rule that tells them by their owner, side, or text alone needs the first of each kind (`Overrides#first_ones`, `ClosedWorld.first_unnamed`).
- What a rule says of one file, worked out again for each set of files that holds it. `Trees.once` keeps it with the tree: `Redefined.analyze` runs 14 times on nearly the same files before the first round.
- The same text under a new String object in each round. `Trees.of` knows a text by its object, so a reader that reads the file again (`Project#own_text`) or writes the same notes again (`GenericTails.rewrite`) gives the object it gave before while the text is the same. With that, and `Trees.of` in the dozen rules of the rounds that still called `Prism.parse`, a whole run on Campfire went from 885 s to 748 s, both side by side on 4 cores.

- A search that a new rule brought back. In one day `rbs` on the shop grew by 18%: `who_runs` searched all the booted app's answers for each call of 1,000 new contract members (3.2 s), `held_lines` made a writer of its own for each question (5 s), and `Compiled` took 330,000 words out of the gems' compiled files to look up 82 (2.4 s). An index, `Signatures.reading`, and a search for the 82 took them back. To find such a growth, profile the same app on both commits, and sort the methods by the seconds they gained.
- `Signatures.guards` rebuilt `Signatures::Writer` on every call (4 times per Shop `rbs` run with the same inputs), and `Signatures.reading` compared `outlines` by `equal?` only, missing 4 times when an equal `Array` was passed anew. Memoizing `Signatures.guards` and comparing `outlines` by `equal? || ==` cut Shop `rbs` CPU time by 1.16 s (-2.3%, 50.11 s to 48.95 s in 4-way ABBA).
- Skipping precompiled binaries for other Ruby minor versions in `Lookup.compiled` when the running Ruby's own copy sits beside them (and keeping every path in `$LOADED_FEATURES`) cut Shop's compiled binary list from 51 files (24.99 MB) to 45 files (10.74 MB), `Reading::Compiled` `read` + `apart?` time from 1.177 s to 0.447 s (-0.73 s / -62.0%), and bytes scanned from 1,852.4 MB to 768.8 MB (-58.5%). In a single 4-way ABBA (48.81 s vs 49.25 s) the ~1 s batch variance masked the -0.73 s saving.
- More machines for the probes. One is ready in 45 seconds, so 20 in place of 12 split the same 270 minutes of a round for about 6 minutes more. In the pull requests of the day after, a round took 27 to 31 minutes, and up to 50 where several ran at once: the cases had grown to 410 minutes. The jobs of all rounds share one limit (38 ran side by side at most, 2026-12-25), so a round has to stay below it.

Measured and dropped (2026-12-25), so do not try them again without a new reason:

- Probe cases forked from a process that did a whole run already: 1.5% less processor time. What every case shares is at most a fifth of a run (the app's boot 13 s, the libraries' signatures 3.5 s, parsing 1.7 s, of 66 s).
- Only the cases whose code a change touches: 21 of 22 merges changed a method that every run on the shop executes.
- Stopping the probes when another job is red, or running them only on a last round: 45% of their minutes went to heads that were replaced, but 7 of 41 such rounds had red probes too, and a last round runs the tests again.
- An index of the texts' writes built on demand (all of them are asked for in the end), and one environment of the libraries' signatures for three readers (1 s at most).
- Replacing `Dir.glob` in `ScarpProject#checked_inputs` with `files_of(@steep)` and skipping `File.read` via `@read_texts`: +0.36 s (+0.9%) in 4-way ABBA on the shop (2026-12-26).
- Collapsing non-word bytes in `Reading::Compiled#read` with `tr_s!("^0-9@A-Z_a-z", "\0")`: drops non-ASCII class names such as `Café`; restricting it to ASCII non-word bytes cut 24.99 MB to 16.83 MB (67.3%) and saved only ~0.33 s in a 5,000-scan microbenchmark (2026-12-26).

Measure each change alone. To compare two versions, run four copies of the shop at once with one version, then the other, in the order ABBA, and compare user and system time: one run differs by up to 25% from the next. Drop one that does not move the number, even if it looks faster.

## 5. Prove the results did not change

1. Compare the output of the reproduced run before and after the change: `diff -r` of `sig/sigfactory/`, and `diff -u` of `.sigfactory/results.json` (only the top-level `"key"` line changes when `lib/` changes, because `results_key` hashes `lib/sigfactory/`; every method, variable, and parameter entry must stay identical).
2. Run the whole suite once: `bundle exec bin/test`.
3. Run `bundle exec rbs-inline --output=sig/generated lib` and `bundle exec steep check`, and commit the regenerated `sig/generated/` with the change.

## 6. Hand it on

- One purpose for each pull request. Give the number before and after, the command, the Ruby, and the machine (cores and memory).
- A speed-up a gem user can notice, such as a faster `sigfactory rbs`, adds a file under `changelog/unreleased/`. A change to CI alone adds none. `changelog/README.md` has the form.
- A change that adds a cache in `lib/` lists every input its key reads, so a reviewer can check that nothing is left out.

## Traps

- A profile taken by a thread that wakes in the process shows waits and file reads far too large, since the thread gets its turn when Ruby gives the lock away. Reading 77 MB of gems takes 0.2 s, not the third of the run that such a profile gave. Use vernier.
- To time what sigfactory does with the libraries of an app that you may not run, unpack the gems of its lock as text (`bin/gem-src`) and call the method of `Reflect` on them.
- A cache whose values reach their own key never lets go, `ObjectSpace::WeakMap` or not: a Prism tree holds the string it was parsed from, and `dup` of a frozen string shares its bytes with it. Parse a copy (`Trees.of`).
- A cache that counts entries keeps old rounds alive. `Declarations.kept` held 4 rounds of each model's file, 294 MB on Campfire; dropping a file's last text when the new one comes left 138 MB. To find such a holder, stop a run at a fixed scarp call (`Open3.capture3`), empty one container at a time, and compare `ObjectSpace.memsize_of_all` after `GC.start`.
- A `GC.start` before each scarp run took 68 s of a Campfire run and lowered the peak by 176 MB only.
- A `Data` instance is frozen. A memo on one needs a holder made outside it.
- A cache of many small files on a network folder is slow and can hit the folder's file limit. Keep such caches on the local disk, as `bin/probe` does by default (`~/.cache/sigfactory/probe`).
- A PR's CI runs on the merge with its base. A speed number from your branch alone can differ from what CI shows after a rebase.
- A slowdown with no known cause: time `check` at the merges between a fast version and a slow one, each in a worktree of its own with a copy of the app, before you profile. The counts of what a run handles (contracted methods, namespaces, files) at both ends name the list that a profile shows being searched.
- To see how an app that you may not run behaves, add the one line that makes it slow to a copy of an app that you may run, and profile that.
- Fewer findings can cost time. A type that does not fit is refused at its first method, and one that fits is compared to the end: once the helpers' interfaces fit the view classes of Campfire, 1,175 findings went and one check took 0.8 s more. Time a fix of what sigfactory writes, in turns with the old signatures over the same app, before you call it a speed-up. To see where scarp itself spends the time, run its release build under `valgrind --tool=callgrind` on one signature file, with `SCARP_RBS_DIR` set to the folder of the rbs gem.
- Of the probes' time, about 80% is the 700 files that change the shop: each is one whole `sigfactory rbs` with a boot, 58 s of processor time on 4 cores (37 s sigfactory itself, 11 to 14 s scarp, 10 s the boot), where a plain case takes 1 s. Reading the bodies of gems took a probes machine from 15 to 22 minutes. Tried on such a run, with no gain: a whole run in the server first, so that its children start with every text parsed; YJIT; other limits for the garbage collector. No step holds more than a sixth of it, so look for work that a run does twice.
- An app where a rule drops nothing proves nothing about the rule. To test that a faster path gives the same answers, compare it with the slow path on a file of small cases that give each answer (`test/other_overloads_test.rb`).
- When reusing `Signatures::Writer` across rounds (`files_for`), clear `@models`: `Model` memoizes its rendered `@parts`, which include method return types from `@results`, so keeping `@models` across decisions hands back stale model signatures.
- vernier hangs in a process that forks, as the read of the booted app does. Put `Process.clock_gettime` around the methods of `Reflect` from a file loaded with `RUBYOPT=-r` there, and use vernier for `exe/sigfactory` alone.

- A parsed text kept for several readers: hand out a copy of the lists. A reader that takes rows out of its list (`queue.shift`) empties the kept one, and types were lost without an error. Compare the rows of a few hundred probes before and after a change of `bin/probe`.

- A regular expression that finds declarations by their keyword can take a word of the comment above for the keyword and pass over the real one. Compare the lazy reader with the eager one on every method of the libraries (16,665 on the shop): that showed 491 wrong answers no test had.
- `actions/download-artifact` with `merge-multiple` writes the artifacts side by side. Files of one name in two of them can end up as a mix of both. Download to a folder each and copy them in turn.
- What a child of `SideBySide` remembers dies with it. `ClassesAbove` kept what it had looked up in the process, a cache was held to that record, and what the children had looked up was gone: the facts were the same, while the next boot could have taken stale answers. Compare `.sigfactory/cache/` of both runs too, not only the output.

## Improve this skill

After the work, follow [Keep a skill current](../README.md#keep-a-skill-current): add the speed-ups that worked, the ones that did not, and the traps you hit, with numbers.
