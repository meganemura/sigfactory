# Files that run apart, code in strings, and names picked at run time

Attacks on the rules that give types to apps with deploy scripts, vendored gems, and class bodies that evaluate strings (d576223e4).

| File | Asks | How to run |
| --- | --- | --- |
| `tool_files.rb` | `ToolFiles` alone, 40 ways by which the app runs a file it leaves out | `ruby -I<checkout>/lib tool_files.rb` |
| `tool_files_shop_cases.rb` | 17 of them in a booted shop | bin/probe, `ONLY=<form>` |
| `string_bodies_shop_cases.rb` | code in a string that a class body runs | bin/probe, `ONLY=<form>` |
| `own_new_and_public_shop_cases.rb` | `super` in a class's own `new`, and `public(*names)` in a class body | bin/probe, `ONLY=<form>` |
| `frames.rb`, `frames_cases.rb` | `FrameWrites` alone, 27 defs with no block and no computed name | `ruby -I<checkout>/lib frames.rb` |
| `frames_shop_cases.rb` | what else holds the ones that it misses | bin/probe, `ONLY=<form>` |
| `list_prepends.rb` | `ListPrepends` alone, 34 texts that Ruby runs first | `ruby -I<checkout>/lib list_prepends.rb` |
| `template_names.rb` | which strings that hold the word ERB `Redefined` takes for prose | `ruby -I<checkout>/lib template_names.rb` |
| `renamed_by_send_cases.rb` | a second name of a definer, given by a send; all are held | bin/probe |

What was wrong on d576223e4:

- `ToolFiles` leaves out a file that a loader it does not know runs: an autoload path, `push_dir`, `Rake.add_rakelib`, a view path, a runner in a shell file, a Thorfile that starts the app through another file.
- A def with a fixed name in a string that a checked class body runs calls a method, and neither the checker nor the rules count the call (`call_fixed`, `call_fixed_self`, `new_fixed`).
- `Order.prepend(Late, **{})` is taken for a list.
- A string with a separator or a space in it, as `"ERB,Haml"`, is taken for prose although the app splits it into names.
