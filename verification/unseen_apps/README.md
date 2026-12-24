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

## The rule of tool files again, at a3b35884f

`tool_files.rb`: 39 of the 40 forms from before count. The last is a shell file, which reaches the rule through `commands:` and counts in the booted shop.
Of the 17 booted forms that were wrong before, 16 are right now. `view_path`, a view folder outside `app/`, is wrong on main too (`view_lib` shows it with a folder below `lib/`).
`tool_files_again.rb` asks the rule about 33 more ways that a process of the app runs a file it leaves out: 19 are let go.
In the booted shop two of them give a wrong type that main does not:

- `shell_def`: a Rake task runs `sh "for f in docs/late/*.rb; do bin/rails runner $f; done"`, and the script holds its call in a method.
- `goes_def`: a shell file does `cd docs` first.

A call at the top of such a script counts all the same (`code_only`, `shell_line`, `goes_into`), and so do folders that the app loads by itself (`lib_folders`), a workflow that names the file, and a file at the root (`root_file`, `root_def`).

The lists of who may run a file have no end: package.json, a Dockerfile, a justfile, `.rspec`, a heredoc.
One question about the file itself closes them: a file that spells the name of a constant which the app's texts define counts as read, whoever runs it.
A file that needs the app names something of the app; a deploy recipe, an Aptfile, and prose name nothing of it.
The questions about the folder's name stay for the files that name no constant, such as a view's template.

## With the question of the constant's name, at 57f87db60

All rows of `tool_files_again.rb` count once the app defines `Order`, and `shell_def`, `goes_def`, and `shell_class` hold the `Integer` in the booted shop.
`right_none`, a script that names nothing of the app, is the control now and keeps `String`.
`shell_word` is still wrong: the script writes the model in lower case alone (`:pack.to_s.classify.constantize`), as `FactoryBot.create(:pack)` does too.
A symbol or a whole string counts as the name when its camelized form is a constant of the app.
The settings of a deploy recipe (`set :user`) are the one place where such a word is usual and means no model, so the question can stay with `docs/` and the root.
