# Try sigfactory on your Rails app

Paste this prompt at the root of your own Rails repository. The agent uses the
[typing skill](../.agents/skills/sigfactory-type-app/SKILL.md) and drafts a
[report](../.github/ISSUE_TEMPLATE/tried-on-my-app.md) about a fictional online store.
You can stop early and keep the results so far.

~~~text
Try typing my Rails app in a fresh detached worktree. Leave my checkout alone.
Never commit or push. Use a fresh test database, no secrets or live services.
Outside the app, export src=$(mktemp -d) and run
git clone --depth 1 https://github.com/meganemura/sigfactory.git "$src"
Use that checkout for the skill, bin tools and gem. In the copy's Gemfile set
gem "sigfactory", path: ENV.fetch("src"), require: false
Keep the app offline. Use bundle install --local with cached gems, preserving
other locked versions. Use the existing RBS collection only if configured.
Put $src/exe on PATH and verify bundle info sigfactory --path resolves to $src.
For new setups run bundle exec sigfactory init. On failure, report the blocker.

Follow $src/.agents/skills/sigfactory-type-app/SKILL.md. Use its stages and ETA updates.
Keep the initial estimate and each stage's wait. Even if stopped early, draft
the report using $src/.github/ISSUE_TEMPLATE/tried-on-my-app.md with the last
verified figures. Label estimates and pending checks. Never guess a result.

Tell the story as a fictional store. Map each identifier consistently to an invented
shop name like Order, Cart or Shipment. Choose unrelated shop concepts if a combination
could reveal the domain. Strip distinctive wording, strings, comments and infrastructure.
Keep the map private and out of the draft. Rebuild minimal examples from scratch, never by renaming source.
Reproduce the same diagnostic if safe or label it unverified. Tell me about real bugs
or security concerns privately only. Omit them entirely from the draft.

Search the entire draft for every original name, including classes, tables, hosts and
people. Require zero matches and reread for identifying combinations before showing it.
If unsure, omit the example and rescan. Show me the exact full draft and separately summarize
redactions and files changed. On every exit, stop trial processes and remove
only the worktree, checkout, database and temporary files you created.
Wait for my explicit approval of the full text before opening an issue at
https://github.com/meganemura/sigfactory/issues with exactly that text.
Without it, leave me the text only.
~~~
