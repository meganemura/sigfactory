# Reading `with` by its name

Some types of a library's reader hold only while no code calls its public writer: `Rails.application`, `Time.zone`, a controller's `request`.
Active Support's `Object#with` calls such a writer for the length of a block, so `Rails.with(application: 7) { ... }` and `Rails.try(:with, application: 7) { ... }` already took the type away.
Two forms did not, and in the booted shop `Rails.application` is 7 in each block:

- `:with.to_proc.call(Rails, application: 7) { ... }`
- `Rails.instance_eval("with(application: 7) { ... }")`

The same two forms, given `zone_default: nil`, make `Time.zone` nil and `Time.current` a `Time`.

The check listed the calls that take the name of a method, and a longer list would miss the next one.
So it now asks for the name itself, once for every reader that has a writer:

- `with` as a symbol or a string counts for every writer, wherever it stands.
- A string that holds Ruby is read as that Ruby. Code that an `eval` takes and that is no literal counts for every writer.
- A computed name counts where it may be `with`: with the keywords that follow in a call, else for every writer.
- A computed name that ends in `=` (`"#{key}="`, `key + "="`) counts for each writer it may be.
- `with_options` hands its keywords on to a bare `with` in its block, so its keywords count like those of `with`. I found this form while I looked for more.

Two uses of the word are no name of a method.
The key of `rescue_from Odd, with: :odd` is an option.
A word in a list of strings, such as a list of stop words, runs only once something makes a method's name of it, and the calls that do so count by themselves.
Without that second exception Lobsters would lose 362 typed calls for one list of stop words.

## Measured

Calls whose result has a type, before and after, on the same base:

| | types from bodies off | on |
|---|---|---|
| CodeTriage | 1,319 to 1,319 | 1,402 to 1,402 |
| Writebook | 2,251 to 2,251 | 2,322 to 2,322 |
| Campfire | 3,294 to 3,294 | 3,334 to 3,334 |
| Lobsters | 7,070 to 7,070 | 7,183 to 7,183 |

The written signatures are the same files, byte for byte, in all eight runs.
On the booted shop every form above is untyped with Steep and scarp, and a control that uses the word in both harmless ways keeps its type (`test/probes/application-with/`).

## Left as it was

The check reads the checked files alone, not a Rake file or `config/`.
A name that says nothing of itself and passes a plain argument is not read as a writer: `Rails.singleton_methods.each { |name| Rails.send(name, 7) }`.
Campfire calls `relation.public_send(direction, size)` in that shape, so reading it as every writer would take types from an app that writes none of them.
