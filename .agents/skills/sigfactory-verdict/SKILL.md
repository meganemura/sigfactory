---
name: sigfactory-verdict
description: Decide CLEAR or HOLD for a change at an exact SHA by looking for its counterexample, as an agent that did not write it. Its maker starts that agent.
---

## Outcome

CLEAR or HOLD on one full head SHA, recorded on that commit with what ran. The report holds each witness: a small program, what sigfactory writes or says on the base and on the head, and what Ruby gives.
Look for the whole class, not the first case. A repair of one spelling comes back with the next spelling, and each round costs more than the search.

## Start

**The maker** pushes the head, and starts one new agent with a checkout of it, this skill, the two SHAs, and nothing else: no reason why the change is right, no list of what was tested. The maker repairs what comes back, keeps each witness as a case in `test/probes/`, and starts a new agent on the new head. That one also gets the old witnesses.

**The agent** did not write or design the change. It works as below, and records its own verdict from a checkout of main: `ruby bin/lane clear SHA --report FILE`, or `hold SHA --report FILE`. The maker records none. If its token may not comment, it hands the file back and the maker posts it unchanged.

## Work

1. Read `git diff BASE...HEAD` in full, before the description and the tests. `ruby bin/lane --diff BASE HEAD` says whether it is judged at all.
2. Write one sentence for each thing the change now types, accepts, or stops reporting: "this is right unless ...". A text that is searched for a name, a list of forms, and an order of events are each such a sentence. Write them for the whole diff first, and give each one a case before you go deep into any.
3. Take each sentence through [the attacks](references/attacks.md), and write the cases, for a type 20 or more in one file ([the form](../../../test/probes/README.md)). Two controls stand beside them: one that is typed on the head, or the file shows nothing, and the thing the change compares itself to, where it says "as X does".
4. Run them on both revisions: `bundle exec bin/probe --ref HEAD --base BASE CASES.rb` prints only the rows that differ, so run it once without `--base` too. Where the change moves a finding of `check` and no type, `scripts/shop_check.rb` compares the lines. It runs about five folders at a time, so screen the spellings first by calling the changed method itself. For a tool, call it with each input, and look for every other caller of what it promises.
5. For each witness, try its nearest neighbors, then cut it down. Say whether the base has it too.
6. Decide. HOLD on a new wrong type, a finding that is lost, right code that is now refused, or a tool that says less than is true, and where you are not sure. A finding lost only in code that nobody would write goes into the report and is no HOLD; a wrong type is one however odd the code. Say which sentence is false, one witness for each way it fails, and the narrowest rule that would close them all. Where the code lists what is dangerous, that is most often a list of what is known to be harmless.

## Evidence

The report starts with the plain lines `Head: SHA` and `Base: SHA`, both in full, then the Ruby and the checker, what was tried and held, and what was not tried. The cases that ran stand in a fenced block, controls too, so that whoever merges can run them again. `bin/lane` refuses a report without these.
A witness ran. An example that was only read is a question, marked so. For leaks compare `sigfactory assumed --leaks --json` with the flows seen, false positives included.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility): the report is public, so invented names only. A verdict neither approves nor merges.

## Traps

- Let the wrong value be neither nil nor false: many types hold nil anyway, and the hole stays hidden. Hand the payload in through the run-time expression, since a source that spells it can trip another guard.
- An `untyped` on the head is no witness in a probe, and a hole that the base has too is no reason for a HOLD, but say it. A premise that `sigfactory assumed` prints is allowed: read its text before you attack what it covers.
- Something else in the Shop or in the same folder can untype the control: a computed `load`, a `prepend`, another case. Ask one question in a copy, and take out of it what gets in the way.
- Match Ruby and the switches of the change, and give each checkout its own `SIGFACTORY_PROBE_CACHE`. `bin/probe` loads every file under `lib/`, so put no notes there.
- After a repair, run the old witnesses, their neighbors, and the controls again before anything new.
