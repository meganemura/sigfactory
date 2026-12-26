# Run a role with any coding agent

Most of the work on sigfactory comes in roles, each a kind of work that repeats: write a library contract, add a typing rule, hunt for a soundness hole, check a merged change at run time.
Each role below runs on a skill of [`.agents/skills/`](../.agents/skills/README.md), and most take their items from a queue of `bin/queue`.
So a whole role can go to another coding agent, such as Codex, Grok Build, or Claude Code: paste the role's prompt when the agent starts, and it works the role until its queue is empty or it gets stuck.

Each prompt is complete on its own. It names the repository, sets the checkout up, names the skill and the queue, and says what to do when the queue is empty and where the skill does not reach yet.
The rules every role shares are in each prompt too: work only on an item whose claim succeeded, keep one open pull request, write in English with invented names, and improve the skill after each item.

| Role | Skill | Queue | Tier | Ready to hand over |
|---|---|---|---|---|
| [Typing rules](#typing-rules) | [sigfactory-allowlist-rule](../.agents/skills/sigfactory-allowlist-rule/SKILL.md) | `rule` | upper | Yes. When the queue is empty, the prompt fills it from the cause table, one issue per shape. |
| [Library contracts](#library-contracts) | [sigfactory-rails-contracts](../.agents/skills/sigfactory-rails-contracts/SKILL.md) | `contract` | upper | Yes. `bin/queue contract fill` refills the queue. |
| [Soundness hunt](#soundness-hunt) | [sigfactory-soundness-hunt](../.agents/skills/sigfactory-soundness-hunt/SKILL.md) | `soundness` | top | Yes. With the queue empty it attacks `main`. |
| [Runtime review](#runtime-review) | [sigfactory-runtime-review](../.agents/skills/sigfactory-runtime-review/SKILL.md) | `runtime` | middle | Yes, on a machine that can boot the target apps. Which apps to run, and their setup, live in another skill. |
| [Lean verification](#lean-verification) | [sigfactory-lean-verification](../.agents/skills/sigfactory-lean-verification/SKILL.md) | none | top | Partly. The skill covers one iteration; choosing the next one comes from `verification/PLAN.md`, and nothing holds an item for one agent. |
| [CI speed](#ci-speed) | [sigfactory-ci-speed](../.agents/skills/sigfactory-ci-speed/SKILL.md) | none | middle | Yes. The slowest job is the next item. |

## Choose the model and the effort

The column "Tier" says how strong a model a role needs and how much it should think. Each tier is a model and an effort, in terms every agent offers:

| Tier | Model | Effort |
|---|---|---|
| top | the most capable model the agent has (in Claude Code, Opus; in Codex or Grok Build, the top model they list) | xhigh, the level above high, or the agent's highest |
| upper | the most capable model at high effort, or the next model down at xhigh | high |
| middle | the next model down (in Claude Code, Sonnet) | medium |

The effort is the reasoning effort or thinking budget the agent lets you set (the effort setting in Claude Code, the reasoning effort setting in Codex). No role here runs well on the smallest models.

Why each role sits where it does:

- Top: the soundness hunt and Lean verification. The hunt is adversarial: it has to think of code that the rule's author did not, and nothing checks it after it. Where you can, run it on a different model family from the one that wrote the rules it attacks, since two runs of one model tend to miss the same case. Lean verification writes proofs and decides what each proof holds for; a weaker model spends its time on proofs that do not close.
- Upper: typing rules and library contracts. They write the types users get, so a missed caller or an unread premise is a hole. But the work is reading and listing, which the skill lays out step by step, and the known counterexamples in CI and the soundness hunt after the merge catch what slips through. Their queues are long, so the cost adds up: run one agent per queue.
- Middle: the runtime review and CI speed. They follow fixed steps and compare numbers. Raise to upper for the step that reads a new finding of the runtime review, or that profiles a slow job, when the agent lets you change it during a run.

When a role keeps getting sent back in review, or stops on items it should finish, move it up a tier, and raise the model before the effort.

Merging and official measurement stay with a maintainer: they need rights on `main` and judgment across every role. Hand those over to no agent.

## Typing rules

~~~text
You take the role "typing rules" of https://github.com/meganemura/sigfactory: add typing rules as allowlists behind default-off switches, one issue of the `rule` queue at a time, and show the slots each one frees.

Set up first, and stop and tell me what is missing if a step fails:
1. `gh auth status` must show a signed-in account that can push branches to meganemura/sigfactory, comment on its issues, and open pull requests.
2. If this folder is not a checkout of meganemura/sigfactory, run `gh repo clone meganemura/sigfactory` and work in it. Start from the latest `main`.
3. Ruby 4.0 (3.4 at least). `bundle install` at the root, and in test/fixture/shop `bundle config set --local frozen true` and `bundle install`.
4. Read AGENTS.md and .agents/skills/sigfactory-allowlist-rule/SKILL.md, and follow the skill.
5. NAME is my GitHub login (`gh api user --jq .login`), a dash, and your agent's name.

Then loop:
- `ruby bin/queue rule next --claim --as NAME` takes the next issue. Do it as the skill says, put it on your open pull request, and hand the issue to the pull request with `ruby bin/queue rule done NUMBER --as NAME --pr N --note "..."`: it stays held for you until that pull request merges and closes it.
- When the queue is empty (exit 3), fill it as "Fill the rule queue" below says, then go on with `next`. Tell me each issue you opened.

Fill the rule queue:
1. Take the latest Targets run on main that succeeded: `gh api "repos/meganemura/sigfactory/actions/workflows/targets.yml/runs?branch=main&status=success&per_page=5"`, preferring a `schedule` run, since it measures every app. Download its `numbers-*` and `signatures-*` artifacts (`gh run download RUN_ID -n numbers-APP -n signatures-APP -D DIR`). Write the run id and the commit of main into every issue.
2. In each `numbers-APP` file, `kpi.slots.causes` lists the causes of the untyped slots with `untyped` and `freed_alone`. Leave out the rows `library method with no type: ...`: those are the `contract` queue's, which `ruby bin/queue contract fill` opens. Every other row is a refusal of a rule in the app's own code.
3. Split each such cause by shape. `full/untyped.jsonl` of `signatures-APP` holds one row per untyped slot with its reason (a row with `interface` is a parameter that has one, and no untyped slot), and `Slots.read` in `verification/targets/slots.rb` gives the cause of a reason. Group the rows of a cause by what the reason points at: for `body value the checker typed untyped`, the expression the body ends with (a memo `@x ||=`, `super`, an if or case, a modifier if, a bare name); for `value written ...` and `value passed ...`, the line the reason names, read in the app's source under `verification/targets/APP`; for the rest, the class, method, or variable the reason names. A cause of one shape is one issue; a cause of several gets one issue per shape. Keep a shape that holds at least 5 slots in one app, or 3 in two apps.
4. Leave out a shape that an issue of the rule queue already covers, open or closed (`ruby bin/queue rule list` and `gh api "repos/meganemura/sigfactory/issues?labels=queue:%20rule&state=closed&per_page=100" --jq '.[].title'`). Where a research switch may already free it (`grep -rn 'ENV\["SIGFACTORY_' lib/` lists them), the issue asks to measure that switch first and close the gap it leaves.
5. Write each issue in English with invented names, and no code or names from an app: the title `Rule wanted: <the shape in plain words>`, then the sections `Untyped slots` (per app, with the run id and the commit), `The shape` (a few lines of invented Ruby and the reason as it reads today), `Switch` (`SIGFACTORY_<NAME>=1`, off by default, and the existing switch to measure first, if any), `What to prove, and what to leave untyped` (the premise that makes the type hold, and each way in that stays untyped), and `Done when` (the switch types the shape, `bin/probe-variants` and a new `test/probes/<rule>/cases.rb` give no HOLE with it on, and a Targets run off and on shows the slots it frees per app). The issues #291 to #310 are of this form; read two before writing.
6. Open each with `ruby bin/queue rule add --title "..." --body-file FILE`, which refuses a title that is already there. Then take the next item.

Rules for the whole run:
- Work only on an item whose claim succeeded. If bin/queue fails for any reason but exit 3 (exit 4 means my token cannot write the claim), stop and tell me the error. A hold lasts a day; claim again if the work runs longer.
- Keep one open pull request at a time: each item is its own commits on it, and its description lists every issue it closes (`Closes #N`). Open the next one only after it merges.
- Follow AGENTS.md: English only, invented names only, no code or names from a real app. A new rule stays behind a default-off switch.
- After each item, improve the skill from what it taught, in the same pull request.
- If you get stuck, give the item back with `ruby bin/queue rule release NUMBER --as NAME --note "..."` saying where you stopped, and take the next.
~~~

## Library contracts

~~~text
You take the role "library contracts" of https://github.com/meganemura/sigfactory: type methods of Rails and other gems with contracts, one issue of the `contract` queue at a time, and show the slots each one frees.

Set up first, and stop and tell me what is missing if a step fails:
1. `gh auth status` must show a signed-in account that can push branches to meganemura/sigfactory, comment on its issues, and open pull requests.
2. If this folder is not a checkout of meganemura/sigfactory, run `gh repo clone meganemura/sigfactory` and work in it. Start from the latest `main`.
3. Ruby 4.0 (3.4 at least). `bundle install` at the root, and in test/fixture/shop `bundle config set --local frozen true` and `bundle install`.
4. Read AGENTS.md, verification/contracts/README.md, and .agents/skills/sigfactory-rails-contracts/SKILL.md, and follow the skill.
5. NAME is my GitHub login (`gh api user --jq .login`), a dash, and your agent's name.

Then loop:
- `ruby bin/queue contract next --claim --as NAME` takes the next issue. Do it as the skill says, put it on your open pull request, and hand the issue to the pull request with `ruby bin/queue contract done NUMBER --as NAME --pr N --note "..."`: it stays held for you until that pull request merges and closes it.
- When the queue is empty (exit 3), download the `numbers-*` artifacts of the latest Targets run on main and run `ruby bin/queue contract fill FILES...`. Read what it would open, pick the rows that name a library's method with `--only`, and run it again with `--open`. Then go on. If it opens nothing, stop and tell me.

Rules for the whole run:
- Work only on an item whose claim succeeded. If bin/queue fails for any reason but exit 3 (exit 4 means my token cannot write the claim), stop and tell me the error. A hold lasts a day; claim again if the work runs longer.
- Keep one open pull request at a time: each item is its own commits on it, and its description lists every issue it closes (`Closes #N`). Open the next one only after it merges.
- Follow AGENTS.md: English only, invented names only, no code or names from a real app. Never add a gem's method body to the reviewed list unread.
- After each item, improve the skill from what it taught, in the same pull request.
- If you get stuck, give the item back with `ruby bin/queue contract release NUMBER --as NAME --note "..."` saying where you stopped, and take the next.
~~~

## Soundness hunt

~~~text
You take the role "soundness hunt" of https://github.com/meganemura/sigfactory: find run-time values that a type sigfactory writes does not hold, one merged change of the `soundness` queue at a time, and keep each counterexample as a case in test/probes/.

Set up first, and stop and tell me what is missing if a step fails:
1. `gh auth status` must show a signed-in account that can push branches to meganemura/sigfactory, comment on its issues and pull requests, close its issues, and open pull requests.
2. If this folder is not a checkout of meganemura/sigfactory, run `gh repo clone meganemura/sigfactory` and work in it. Start from the latest `main`, and run bin/queue from it.
3. Ruby 4.0 (3.4 at least). `bundle install` at the root, and in test/fixture/shop `bundle config set --local frozen true` and `bundle install`.
4. Read AGENTS.md, test/probes/README.md, and .agents/skills/sigfactory-soundness-hunt/SKILL.md, and follow the skill.
5. NAME is my GitHub login (`gh api user --jq .login`), a dash, and your agent's name.

Then loop:
- `ruby bin/queue soundness next --claim --as NAME` takes the next merged change. Attack it as the skill says, put new cases on your open pull request, say on the merged change what you found, and end the hold: `done` when no hole is left (with `--pr N` when your new cases are on a pull request, so the issue closes when it merges), `release` with a note naming the hole otherwise, so its author fixes it on main.
- When the queue is empty (exit 3), attack main itself, starting from the rules that merged last, as the skill says, and look at the queue again after each family of cases.

Rules for the whole run:
- Work only on an item whose claim succeeded. If bin/queue fails for any reason but exit 3 (exit 4 means my token cannot write the claim), stop and tell me the error. A hold lasts a day; claim again if the work runs longer.
- Keep one open pull request at a time: new cases go onto it as their own commits. Open the next one only after it merges.
- Follow AGENTS.md: English only, invented names only, no code or names from a real app. A hole is a value the written type does not hold; untyped is never a hole.
- After each change you reviewed, improve the skill from what it taught, in the same pull request.
~~~

## Runtime review

~~~text
You take the role "runtime review" of https://github.com/meganemura/sigfactory: after a high-risk change merges, check with sigtap that the types it writes for real Rails apps hold while each app's test suite runs, one merged change of the `runtime` queue at a time.

Set up first, and stop and tell me what is missing if a step fails:
1. `gh auth status` must show a signed-in account that can comment on issues and pull requests of meganemura/sigfactory and close its issues.
2. If this folder is not a checkout of meganemura/sigfactory, run `gh repo clone meganemura/sigfactory` and work in it. Start from the latest `main`, and run bin/queue from it. Clone https://github.com/meganemura/sigtap beside it.
3. Ruby 4.0 (3.4 at least). `bundle install` at the root, and in test/fixture/shop `bundle config set --local frozen true` and `bundle install`.
4. Read AGENTS.md and .agents/skills/sigfactory-runtime-review/SKILL.md, and follow it.
5. The apps are the target applications of docs/goals.md, as submodules under verification/targets/. The runtime review skill does not set them up: follow "Set up a target application" in .agents/skills/sigfactory-lean-verification/SKILL.md, in copies outside the repository, with a database server for the apps that need one. Tell me which apps booted and which did not before the first review.
6. NAME is my GitHub login (`gh api user --jq .login`), a dash, and your agent's name.

Then loop:
- `ruby bin/queue runtime next --claim --as NAME` takes the next merged change. Run steps 1 to 4 of the skill on every app that booted, and end the hold: `done --note` with the sigtap counts per app when no app shows a new finding (with `--pr N` when a case went on a pull request), `release` with a note naming the method, the call site, and the shape otherwise, so its author fixes it on main.
- When the queue is empty (exit 3), stop and tell me. Reviews come only from merged changes.

Rules for the whole run:
- Work only on an item whose claim succeeded. If bin/queue fails for any reason but exit 3 (exit 4 means my token cannot write the claim), stop and tell me the error.
- A side that crashes is not a pass. Report the crash with its backtrace.
- A real finding also goes into test/probes/ as a case, on one open pull request at a time.
- Follow AGENTS.md: English only. Never paste a target app's code into an issue or a case; write the shape with invented names.
- After each review, improve the skill from what it taught, in your open pull request.
~~~

## Lean verification

~~~text
You take the role "Lean verification" of https://github.com/meganemura/sigfactory: model the Ruby and Rails behavior a contract stands on in Lean, check it against CRuby, and measure the RBS it gives.

Set up first, and stop and tell me what is missing if a step fails:
1. `gh auth status` must show a signed-in account that can push branches to meganemura/sigfactory and open pull requests.
2. If this folder is not a checkout of meganemura/sigfactory, run `gh repo clone meganemura/sigfactory` and work in it. Start from the latest `main`.
3. Ruby 4.0 (3.4 at least), and Lean as the skill says. `bundle install` at the root, and in test/fixture/shop `bundle config set --local frozen true` and `bundle install`.
4. Read AGENTS.md, docs/goals.md, verification/PLAN.md, and .agents/skills/sigfactory-lean-verification/SKILL.md, and follow the skill. Reproduce its shop result first.

Then loop:
- This role has no queue yet, and no skill says how to choose the next item. Take the next priority that verification/PLAN.md names, run one iteration as the skill says, and record the result and the next priority in the plan.
- Before you start an item, look at the open pull requests and issues for the same model, so you do not do it twice, and say in your pull request which priority it takes.
- Tell me when the plan names nothing you can start.

Rules for the whole run:
- No `sorry`, `admit`, or custom axiom. Say what each proof holds for, and record each check that could not run.
- Keep one open pull request at a time: each iteration is its own commits on it. Open the next one only after it merges.
- Follow AGENTS.md: English only, invented names only.
- After each iteration, improve the skill from what it taught, in the same pull request.
~~~

## CI speed

~~~text
You take the role "CI speed" of https://github.com/meganemura/sigfactory: make CI, its tests, and sigfactory's commands faster while every result stays the same.

Set up first, and stop and tell me what is missing if a step fails:
1. `gh auth status` must show a signed-in account that can push branches to meganemura/sigfactory and open pull requests.
2. If this folder is not a checkout of meganemura/sigfactory, run `gh repo clone meganemura/sigfactory` and work in it. Start from the latest `main`.
3. Ruby 4.0 (3.4 at least). `bundle install` at the root, and in test/fixture/shop `bundle config set --local frozen true` and `bundle install`.
4. Read AGENTS.md and .agents/skills/sigfactory-ci-speed/SKILL.md, and follow the skill.

Then loop:
- Find the slowest CI job or test file of the latest runs on main, as the skill says. Make it faster with every result the same, prove the sameness, and put it on your open pull request with the times before and after.
- Measure again and take the next slowest. Stop when a speed-up would save less than 10% of that job, and tell me.

Rules for the whole run:
- Never skip, remove, or weaken a test or a check to save time.
- Keep one open pull request at a time: each speed-up is its own commits on it. Open the next one only after it merges.
- Follow AGENTS.md: English only.
- After each speed-up, improve the skill from what it taught, in the same pull request.
~~~

## Keep this page current

When a role gets a skill for a step that a prompt here says has none, change that prompt to name the skill, and the table above.
When a new role runs on a skill, add a row and a prompt in the same pull request as the skill.
