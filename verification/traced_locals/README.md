# A local that a tracer writes

`zlocal = 1`, then a tracer gives the local a class, then `zlocal.define_method(:x)`. The literal in sight does not show that the call defines nothing.

`cases.rb`: 8 spellings of the tracer and 12 uses of the local, with a number and with a list, and two right forms.

| Head | Wrong of 40 |
|---|---|
| main 72664fcac | 16 |
| 38e58784b | 3 |

The three name the class `TracePoint` in parts: `Object.const_get("Trace" "Point")`, a join, and a search of `Object.constants`. The guard looks for the word. Each of them also spells `local_variable_set`, so a guard that asks for a way to write through a Binding would see all three.
