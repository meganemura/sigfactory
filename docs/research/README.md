# Research journal

We track how [the goals](../goals.md) translate into application signatures and safe edits. Each entry records what changed our understanding, including failed hypotheses. A fixture result alone does not establish a change in a released version.

See [From proof to generated Ruby signatures](inference-transfer.md) for the rule inventory and measurement protocol.

Start with the [Generate, Verify and Change rule catalog](verification-catalog.md) for applicability tests, failure cases and evidence boundaries.

## Entries

### 2026

- [December](2026-12/) · [17 — When can we trust the result of `params.permit`?](2026-12/17.md)
- [December](2026-12/) · [18 — Which overrides can their own body type?](2026-12/18.md)
- [December](2026-12/) · [19 — How should derived library signatures rest on each other?](2026-12/19.md)
- [December](2026-12/) · [20 — When should a generated overload count as verified?](2026-12/20.md)
- [December](2026-12/) · [20 — When does Ruby still call the reviewed definition?](2026-12/20.md#when-does-ruby-still-call-the-reviewed-definition)
- [December](2026-12/) · [21 — Which initializer guarantees survive later calls?](2026-12/21.md)
- [December](2026-12/) · [22 — When does a type have to go, instead of getting one more rule?](2026-12/22.md)
- [December](2026-12/) · [23 — What can a signature say when the class is not known?](2026-12/23.md)
- [December](2026-12/) · [25 — Places grew, names did not, and what an application keeps to](2026-12/25.md) · [24 — Which count is the number, and how far can one day go?](2026-12/24.md)
- [December](2026-12/) · [26 — Where can a written type break?](2026-12/26.md)
- [December](2026-12/) · [27 — How much of an edit can generation skip?](2026-12/27.md)
- [December](2026-12/) · [28 — Why did one delegate suppress column readers?](2026-12/28.md)
- [December](2026-12/) · [29 — What can templates and enum history tell us?](2026-12/29.md)
- [December](2026-12/) · [30 — What did the checker, tests, and boot establish?](2026-12/30.md)
- [December](2026-12/) · [31 — What can a successful call hide?](2026-12/31.md)

### 2027

- [January](2027-01/) · [1 — Can one wide assumption type many places?](2027-01/01.md)

## How to add an entry

Use the date of the observation in Japan (JST). Create `YYYY-MM/DD.md` on the first finding of the day. Append later findings under separate headings in the same file. A finding that needs a page of its own goes in `YYYY-MM/DD-topic.md`, and the day's page links to it. Add a month link here on its first entry. Link follow-ups to the earlier experiment and keep the original observation intact.

Start with the decision and the evidence that changed it. Include enough detail to repeat the comparison. Use the following outline for each question.

```markdown
## Question

**Hypothesis.** What would we expect, and under which assumptions?

**Experiment.** Identify the revision, input, settings and control.

**Result.** Give the unit, denominator, before and after, and missing observations.

**Counterexample.** What would invalidate the inference?

**Decision and next test.** What can we safely use, and what is still open?
```

Distinguish fixture experiments, conditional proofs and application measurements. Count newly typed positions and regressions separately. Record false findings and incorrect edits separately. Keep missing data visible and use synthetic examples for application code.
