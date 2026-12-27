# Replaying a frozen comparison

This is a working snapshot. The five labels in `groups.json` describe the
original review of 1,009 public Rails definitions at
`ae2b7b9d31db2833648537b149ad41aeefc6089d`. They contain no application
observations. The labels are review categories, not a subtyping proof.
Use the original groups for historical comparisons even if a new contract
has since been added. The sibling inventory and call tools can also
compare a new snapshot and examine method bodies by version.

In an isolated checkout of an approved revision, use the same checker
revision, Ruby, locked bundle, test environment and generated signatures
as the run that saved the facts and inference decisions. Mount this
directory read-only outside the application. Run from the application root
with the checker's Gemfile. A missing decision set requires preparation
of the matching workspace. Never combine facts from different revisions.

```sh
umask 077
export BUNDLE_GEMFILE="$CHECKER/Gemfile" BUNDLE_FROZEN=true RAILS_ENV=test
bundle exec ruby -I"$CHECKER/lib" "$REPLAY/calls.rb" > "$PRIVATE/one.json"
```

Repeat with a distinct private output for each target. Supply exactly one
output per target to the summarizer. Only the totals may be shared.

```sh
ruby "$REPLAY/totals.rb" "$PRIVATE/one.json" "$PRIVATE/two.json" "$PRIVATE/three.json"
```

The historical three-target totals are 41,404 source sites and 918
unique matches, split into 260 same, 52 narrower Rails, 222 narrower
sigfactory, 15 potential conflicts and 369 missing direct contracts.
These are site counts, not distinct methods or execution frequencies.
Skip generated calls, normalize singleton declarations and deduplicate
the declarations at each site. Only a single declaration in the inventory
counts. The other sites remain outside the five buckets.

The examples are standalone synthetic probes. Some replace core methods,
so each belongs in a separate disposable Ruby process. They are not part
of the replay. A witness can disprove a type but cannot certify it.
