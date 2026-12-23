# The type of an attribute writer

The rule on paper types `attr_writer`, `attr_accessor`, and their `mattr_` and `cattr_` kin as `def name=: [Value] (Value) -> Value`: such a method gives back what it is handed. The type is true of every value. These scripts ask when the text shows that such a writer stands, and what a checker says once it is written.

```bash
bundle exec bin/probe --checker scarp verification/attribute_writers/cases.rb
ruby verification/attribute_writers/right_sides.rb FOLDER    # then steep check --severity-level=hint in each folder
```

## Where the writer does not stand

`cases.rb` adds 31 cases to those of `test/probes/kept-arguments`: the writer is taken away (`remove_method` in the class, after it, by `send`, in a method, under a computed name), undefined where `method_missing` answers, replaced by a later `attr` with `true`, by a refinement, by `method_added`, or named by a macro line that never runs (in a condition, in a block over no value, after a `raise`). No case kept a type that the run did not hold, with scarp. A generic class or module whose own parameter is called `Value` reads the type as the method's own, and `rbs validate` accepts it.

## What it brings to the checked code

The value of an assignment is its right side, whatever the method gives back, so no `self.name = value` reads the new result. The parameter does reach the right side, as the type that the checker expects there. With `Value` in place of `untyped`, a literal that takes its type from what is expected no longer has one.

`right_sides.rb` writes 49 right sides, each on `self` and on another object, under four types of the writer. Lines at the level of hints, the same number with Steep 2.1.0 and scarp:

| the writer's type | lines |
| --- | --- |
| `(untyped) -> untyped` | 17 |
| `[Value] (Value) -> Value` | 39 |
| the two as overloads, the generic one first | 39 |
| `[Value] (Value \| untyped) -> Value` | 17 |

The 22 more are 8 warnings `Empty hash doesn't have type annotation` (`self.settings = {}`), 12 hints that the type given to a block or a lambda is ignored, and 2 hints on a `break` without a value. None is about a mistake in the code. A warning is what `sigfactory check` prints, so `self.settings = {}` on a plain accessor is a new line there.

## Condition

**The type written for the parameter brings no line to an assignment that had none.** A parameter that stays `untyped` meets it. So does a check that leaves out exactly the lines at the right side of an assignment to a writer with this type, though a plain `steep check` still prints them.
