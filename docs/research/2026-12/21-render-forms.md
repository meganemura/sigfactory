# Which renders give a String in a real application?

**Hypothesis.** One gate decided the type of every `render`: each template
had to end with Action View's own buffer, and no code could send a computed
name. One Jbuilder file or one `public_send("#{name}=", value)` left every
render untyped, also `render json:`, which reaches no template.

**Change.** `render` has an overload for each way its value is settled:
`json:`, a text, a template, and any other. Only the template overload
depends on the templates. The gate reads the Ruby that the registered
handler compiles a template to, so it names no template engine. A computed
name closes the gate only where its literal parts leave room for a method
that moves the template lookup.

**A hole on main.** A template whose last statement reads the buffer can
still give an Array: a helper that it calls runs `@output_buffer = ["x"]`,
and Rails 8.1.4.1 returns the Array from the action. The contract took the
absence of such a helper for true. Now the booted app checks it. No file of
the app and no gem file with a view helper may name the buffer, and no
helper of the app may write by a name it computes. A `to_json` of a gem was
taken for true in the same way. Now its body is read too. All three apps
pass both checks.

**Counterexamples kept.** `render json:` of an app with its own `json`
renderer, or with its own `to_json`, can give an Integer or an Array. A
template that returns early, rescues its body, or rebinds the buffer can
give another value. `inline:`, `stream:`, and `xml:` stay untyped.

**Result.** Local runs with the default switches, internal slots:

| App | Before | After | Lost |
|---|---:|---:|---:|
| Writebook | 178 | 198 | 0 |
| Lobsters | 418 | 418 | 0 |
| Campfire | 45 | 45 | 0 |

Three of the 20 slots in Writebook come from four Active Record bodies of
Rails 8.2 that were read and accepted. With `SIGFACTORY_RESPOND_TO=1`
Writebook goes to 212.

**Reading.** `render` is typed in Campfire and Lobsters too, but another
cause holds each slot there. In Lobsters, a call with an untyped argument
anywhere in a method marks the whole result as untyped. That holds back 40
of the 68 marked methods whose own result is typed.

**Open.** A type of the value that reads only its own calls. CodeTriage,
whose templates are Slim, has no local run yet.
