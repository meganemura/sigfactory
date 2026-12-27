# Draft check experiment

Run from an application with generated signatures. Use the same Ruby,
bundle, working directory and checker as for the regular draft check.

    bundle exec ruby /path/to/bin/check-hand-watch --watch

The first report includes all draft messages. Later reports show changes
to stdout and repeat the current summary on stderr. An empty diff says
nothing about uncovered calls, leaked values, boot checks or tests.
The checker rebuilds the project each time. It does not regenerate RBS.
Changes saved during a check discard that report and trigger a retry.

For a client, omit `--watch`. Write one line containing `check` and wait
for one JSON line before writing another request. Read `status`, `stdout`
and `stderr` as the exit status and streams of a normal draft check.
A response with `error`, EOF or a failed worker is not a result. Retry
with a fresh process. Close stdin or send `quit` to stop. The worker also
exits after ten idle minutes or if its parent exits. Use a platform with
Ruby fork support.

By default only Ruby is preloaded. To try the experimental full-project
checker, set `SCARP_EXECUTABLE` to the absolute path of a build supporting
`serve --checks` and set `CHECK_HAND_SERVE=1`. Keep the environment fixed
for the life of the client. The client may fall back to a regular check
when it cannot obtain a document from the server.

From this repository, run the comparison with the same environment:

    SEED=1661 bundle exec ruby verification/experiments/check_hand/replay.rb

This uses a temporary project and reports elapsed seconds. Any difference
in either stream or the exit status aborts the run. Run multiple seeds.
Do not infer edit latency on a large project from this small sample.

    bundle exec ruby verification/experiments/check_hand/watch_inputs.rb

This exercises actual save notifications and compares the displayed changes
and status with fresh checks. A Steepfile may select extensionless files.
The prototype hashes all regular files in the mirrored tree, including
linked directories, so keep unrelated large trees out of the test project.

    bundle exec ruby verification/experiments/check_hand/worker_order.rb

This scarp regression checks that a signature edit in an earlier job can
change a diagnostic in an unrelated Ruby file. The worker shares a fresh
variable counter across files. Do not reuse a later answer based on direct
references alone. Compare the actual messages including variable numbers.

Set `CHECK_HAND_STEEP=1` with the scarp checker to keep the Steep service
used to review ambiguous overloads. This experiment can be used with or
without `CHECK_HAND_SERVE=1`. It recreates the mirror at a stable private
path, sends changed signatures to Steep and checks the candidates again.
Changes outside the handwritten signatures replace the worker. A removed
signature makes Steep rebuild its environment. Failure or a concurrent
edit invalidates the worker. The existing isolated mode remains the default.

    CHECK_HAND_STEEP=1 bundle exec ruby verification/experiments/check_hand/choice_edits.rb

This changes only the second overload and compares each result with a new
process. The unrelated-file and random edit checks above also accept this
setting.

On Linux, set `CHECK_HAND_EVENTS=1` with `CHECK_HAND_STEEP=1` to try
inotify when the current bundle already provides rb-inotify. The default
still polls contents. The experiment reads signatures every time. It watches
the rest of the tree and rehashes all of it on any event, queue overflow or
after 30 seconds. This interval also bounds the time between scans for
changes without notifications when idle, such as memory-mapped writes.
Use the default for remote filesystems or editors relying on such writes.
Unavailable notification support, unresolved links and watch limits fall
back to full polling. No previous check result is returned from a cache.

With the incremental worker, set `CHECK_HAND_DECLARATIONS=1` to reuse
generated member locations for identical paths and contents. Every edit
recomputes which members to mask. The handwritten declarations are always
parsed again. Run `overlay_edits.rb` with this setting to check changes
to types, member names, method kinds and generated files.

Run `watch_link.rb` with event monitoring to test an atomic replacement
of an intermediate link outside the project. The watcher checks the device
and inode behind each visible symlink before it trusts a quiet event queue.

Set `CHECK_HAND_TEST_REVIEW=1` with the incremental worker to try skipping
the Ruby review of additional test callers when the scarp document has no
call reaching any draft member. The checker still reads the test sources.
The argument review has no return bodies for these files. A match, even
an uncertain one, takes the normal path. This condition is specific to
the current extra-test review rules.

    CHECK_HAND_STEEP=1 CHECK_HAND_TEST_REVIEW=1 bundle exec ruby verification/experiments/check_hand/test_reviews.rb

This compares both streams and exit codes and checks that the baseline
still reports array and hash arguments that may be nil.

With the above test review setting and a server supporting call filters,
`CHECK_HAND_FILTER=1` sends the additional paths and declaration names to
the checker. Only an explicit absence reply skips the JSON transfer.
Drafts covering Array or Hash instance methods still request the entire
document because tuple and record calls can omit those declarations.

With the incremental Steep worker, serve checks and test reviews enabled,
`CHECK_HAND_OVERLAP=1` sends the extra test request as soon as the app
document arrives. A Ruby fiber keeps the test mirror open while the main
check processes the app document. Only the external checker runs in
parallel. The test project supplies the final list for reflective writes.
Even when the main check fails, drain the pending reply before removing
the workspace or accepting another check.

    bundle exec ruby verification/experiments/check_hand/overlap.rb

This injects an interruption after sending the extra request, then compares
both streams and exit status after test edits, including reflective writes.
The experiment still checks all requested inputs and runs no tests.

With the incremental worker, `CHECK_HAND_MIRROR_LIST=1` enumerates ordinary
signature directories in the private mirror using relative glob results.
It reads the directory on every request and applies the current target and
group ignores. File patterns, globs, and paths outside the mirror still
use the original loader. To compare the intermediate file lists as well
as the final answers, run:

    bundle exec ruby verification/experiments/check_hand/mirror_list.rb

With the incremental worker, `CHECK_HAND_TREES=1` keeps ScarpProject's
Ruby parse table across saves in that worker. Each new document checks
the path and the full text passed to the parser before using a tree and
its parent links. Diagnostics and type data still come from the current
document. The table disappears when the worker exits.

    bundle exec ruby verification/experiments/check_hand/trees.rb

This checks two hits and two misses, including a same-length Ruby edit
with the original modification time restored. All four answers must
equal those from separate processes.

With the incremental worker, `CHECK_HAND_OVERLOADS=1` retains separate
DeclaredOverloads indexes for the app and the additional test checks
so that overlapping requests cannot replace each other's entries.
Each new document still enumerates all signature paths, including
libraries, and passes their full texts to `read` to refresh the index.
Diagnostics belong to the current document. The regression test checks
aliases after same-length edits and a rename.

    bundle exec ruby verification/experiments/check_hand/overload_index.rb
