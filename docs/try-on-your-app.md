# Try sigfactory on your Rails app

Paste the prompt below at the root of your Rails repository. You can stop
early and keep the private results. The [typing skill](../.agents/skills/sigfactory-type-app/SKILL.md)
and [issue form](../.github/ISSUE_TEMPLATE/tried-on-my-app.md) come from the same checkout.

Use Ruby 3.4 or newer. Before isolation, cache the locked gems for your platform
and the checkout’s Steep 2.2.x dependencies outside the app. Fetch trusted
archives and verify checksums without running the app. Point BUNDLE_CACHE_PATH
at that cache and set BUNDLE_NO_PRUNE=true so Bundler keeps the checker gems.

~~~text
Type my Rails app in a fresh detached worktree at HEAD. Never commit, push or edit my
original checkout. Run the app offline with a disposable test database and no secrets.

Outside the app export a new private temporary directory as src, then run
git clone --depth 1 https://github.com/meganemura/sigfactory.git "$src"
Use that checkout for the skill, bin tools and gem. In the copy's Gemfile set
gem "sigfactory", path: ENV.fetch("src"), require: false
Run BUNDLE_NO_PRUNE=true bundle install --local. Check the lock diff. Allow only
the tool and required checker changes in this copy. Record and freeze those versions.
Put $src/exe on PATH. Verify bundle info sigfactory --path resolves to $src.
Use an existing RBS collection if configured. Load and verify the schema in the
disposable test database before running bundle exec sigfactory init for a new setup.
By pasting this I allow sigfactory to start the app in this copy: run bundle exec sigfactory allow there.
If setup fails, report the blocker and elapsed time privately and clean up.

Follow $src/.agents/skills/sigfactory-type-app/SKILL.md with its stage and ETA updates.
Even on early stop, draft a private report from $src/.github/ISSUE_TEMPLATE/tried-on-my-app.md
using the last verified figures, initial estimate and waits. Mark unknowns pending.

Tell a fictional store story. Map each identifier consistently to an invented shop
name like Cart or Shipment. Change concepts to hide revealing combinations. Remove
distinctive wording, comments, strings and infrastructure. Keep the mapping private and out of the report.
Write minimal examples from scratch. Reproduce the diagnostic or mark it unverified.
Tell me about real bugs and security concerns privately only. Never include them.

Scan the entire draft for all original names including classes, tables, hosts and
people. Remove matches and rescan to zero. Omit anything still identifiable.
Show me the exact title and body. Separately return signatures, evidence, changed
files and redaction categories privately. Always stop trial processes and remove
only your worktree, checkout, test database and scratch files, even on failure.

Wait for my explicit approval of that exact text before filing it at
https://github.com/meganemura/sigfactory/issues. Otherwise give me the draft only.
~~~
