# Review shared assumptions

Run `sigfactory assumed --roots` from the application root with inference enabled.
This whole-project report combines the ordinary assumptions with the evidence
from `assumed --leaks` for handwritten signatures. A signatures pass can take
as long as a separate leak report. Keep the project unchanged during both passes.

Read standard error alongside the report, including when saving JSON.
An `Incomplete leak report` warning means some inferred types did not settle or
the checker could not fully check a Ruby file or template. A missing call site or write
can leave a claim without evidence. Recheck after fixing the reported files.

Each line gives the source, review status, number of supported types, one
subject or source location, failure condition and a check. Start at the top.
If a value might be missing, for example, check the caller that supplies it
and put a guard there before relying on the types downstream.

* A library entry groups shipped contracts with the same stated premise.
  Check whether the application overrides the implementation.
* Application entries include inference conditions and handwritten claims.
  Two handwritten claims share a row only for the same kind of evidence,
  location and reason. Without a location each keeps its own subject.
* Unknown means that the readers could not establish a cause. An unknown
  count means the reader supplied no number of affected types. Counts are
  distinct subjects within each entry or the aggregate given by inference.
  Several entries can support the same type. Do not add the counts together.

Use `sigfactory assumed --roots --json` for one JSON object per line.
Each entry lists the handwritten claims behind it in `declarations`. Each
claim includes its signature file (`path`), line, column, type and subject.
Overloads of the same method can have different declarations even when the
subject counts only once. If the report has no column and multiple claims
match the line, type and subject, it lists every matching column.

Inspect `subjects` for all the affected names. The tool does not infer
transitive dependencies between differently worded conditions. An agent
can investigate these separately. A diagnostic may describe an unreachable
call and still needs review.

## Checks at method entry

Both reports count checks at entry separately from checks at call sites on
standard error. A check such as `raise ArgumentError unless String === name`
can protect the body even if the caller is unknown. Put checks for required
arguments together at the start of the method, before any other statements.
A message can include the rejected argument's `inspect` when the application
does not replace that method. For example,

```ruby
raise TypeError, "invalid size: #{size.inspect}" unless Integer === size
raise TypeError unless String === name
```

A wrong value still reaches the call and raises at runtime. This only covers
the definition with the guard. The reports keep later writes for review.

For a positional rest parameter, check each value before using the array,
for example `items.each { |n| raise unless Integer === n }`. Passing the array
on can expose it to mutation. A class check also leaves open any promise
that requires a saved record.

## Record a source check

Keep `.sigfactory/premises.json` local. Copy the library entry's `id` as
the key, and its `stamp` into the record. For example, after reading the
locked source of a dependency of a fictional shop, a record might look like this.

```json
{
  "replace-with-id": {
    "stamp": "replace-with-stamp",
    "gem": "shop_cart",
    "version": "1.2.0",
    "evidence": "Cart#items copies the array before returning it."
  }
}
```

For Ruby use `ruby` and its version. The stamp covers the running Ruby
description and the entire Gemfile.lock including git revisions. The ID covers
the condition and subjects. A change to either invalidates the review.
Use the full version from the lock including any platform suffix. Review
local path dependencies and application overrides again after source edits
even if their versions stayed the same. A reviewed row stays visible and
has no effect on generated signatures or checking.

## Keep the evidence behind each group

When you need all three reports, run one command from the app root.
Keep the output private, outside the project.

```sh
work=$(mktemp -d)
bundle exec sigfactory assumed --roots --json --with-inputs > "$work/review.json"
```

This writes one JSON object with three arrays. `assumed` holds the rows of
`assumed --json`, `leaks` those of `assumed --leaks --json`, and `roots`
those of `assumed --roots --json`. The grouping uses the same two passes
that produced the input rows. There is no need to repeat either command.
With no handwritten signatures the leak pass is skipped and `leaks` is
empty. Check the exit status before using the output. A failed pass
produces no combined report.

## Preview a changed declaration

After generating signatures, edit a handwritten type and ask for its starting
line, for example `sigfactory assumed --leaks --preview sig/hand/cart.rbs:7`.
Omit the line to inspect a file or omit all paths to inspect all handwritten
claims. Use project-relative paths. Several types can start on one line.

This is an incomplete first look. It uses matching saved inference decisions when available and checks the signatures
on disk without inferring types or checking freshness. The checker can itself
rely on the declaration under review. Every claim remains unverified.
Run `sigfactory assumed --leaks` afterwards for the full investigation.

With `--json` the preview is one object with `complete: false`, a notice
and a list of claims. Each claim identifies its RBS location. Where available,
`open` lists sites with untyped values and `typed_places` counts observations
with a type. A type can still be wrong. Null means no corresponding observation
was available. Never feed a preview to readers of full reports.

An attribute can have separate claims for storage, the reader and the writer
at the same RBS location. For example, the preview of `attr_accessor label`
on `Desk` lists `@label of Desk` for writes to the variable, `reader Desk#label`
for return values and `writer Desk#label=` for arguments at calls. A write to
the variable alone supplies no observation for either method.

For an instance variable, `writer_sites` lists matching automatic writer
definitions found in checked Ruby files. Check what callers can store there
even when every direct assignment has a type. These sites are separate from
`open`. A null value does not rule out inherited or dynamically defined writers.

For a writer argument, `possible_calls` lists compound or multiple assignments
with the same writer name, such as `desk.label ||= value` or
`desk.label, other = pair`. Check the receiver and the assigned value at each
site. The name alone cannot show which writer ran. The full report marks
these candidates as `unread`.

If the checker skips a Ruby file or stops partway through it, the preview
reports the count and lists the paths. In JSON, `unchecked_files` contains those paths, or `null`
when there were no claims to check. An empty list still leaves every claim
unverified. Check for stale generated signatures that duplicate a handwritten
declaration before interpreting missing observations.
