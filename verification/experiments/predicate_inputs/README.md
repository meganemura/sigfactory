# When does a comparison return nil?

Run the three tests from the repository root with the locked dependencies.

```sh
for test in verification/experiments/predicate_inputs/*_test.rb; do
  bundle exec ruby "$test" || exit 1
done
```

In `tag == :@ident && names.include?(text)`, a false comparison returns
false and a nil comparison returns nil. A truthy comparison lets the
membership test decide the result. Knowing that the membership test
returns a Boolean therefore leaves one question about the comparison.
Can it return nil?

The probe exercises five predicates through their callers. Four consume
Ripper arrays and one consumes a parser node built by Steep. For each
predicate, matching and nonmatching source give true and false. The third
run starts from matching source and replaces one tag or local variable
name with an encoding converter. Ruby's converter equality returns nil
when compared with the symbol. The probe observes the predicate's return
directly because the caller may discard the distinction between nil and false.

The altered trees are synthetic. These examples show why a guarantee for
parser output needs evidence about where the compared values came from
and whether they changed. They do not show a source file that makes the
parser emit a converter. The checks describe the current behavior. If a
predicate starts normalizing its result, revisit the corresponding example.
