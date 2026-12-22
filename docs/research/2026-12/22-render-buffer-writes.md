# 22 — Can a helper change what `render` returns?

## Question

A template that Action View compiles ends by reading `@output_buffer`. Does that make the result of `render` a String?

**Hypothesis.** Yes, if the template itself does not write the buffer. The contract took for true that no helper replaces it.

**Experiment.** A shop with `<% replace_buffer %>` in a template and a helper that runs `@output_buffer = ["x"]`, on Rails 8.1.4.1. The inferred type of the action is compared with the value it returns.

**Result.** The action returned `["x"]`, and its type was `::String`, with Steep and with Scarp. The booted app now reads the files that define the methods its views answer. The type is `untyped` where one of them names the buffer, and where a file of the app sends a name it computes, hands a computed name to a method it names by a symbol (`send(:instance_variable_set, name, value)`), or calls `assign` of Action View with keys it computes. A shop with a helper that leaves the buffer alone keeps the String.

**Counterexample.** A gem's helper that writes the buffer by a name it computes is not found. The contract states this as an assumption.

**Follow-up.** The check first counted any mention of `view_assigns`. Two controller specs of Lobsters read it, and 22 actions lost their type. A call of it reads a new hash, so only a definition counts now.

**Decision and next test.** Keep the check on by default, since it only takes types away.
