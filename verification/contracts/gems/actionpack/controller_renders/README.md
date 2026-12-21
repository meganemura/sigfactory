# Controller renders

What a controller's `render` gives when it returns: the String body it set.
The type has an overload for each way the value is settled: `json:`, a text (`plain:`, `html:`, `body:`), a template, and any other render, which gives `untyped`. The gem lists what it still takes for true (`sigfactory assumed`).

## What the gem writes

`ActionController::Instrumentation#render` has these overloads, and the checker takes the first that fits:

| A render with | gives | where |
|---|---|---|
| `json:`, and `status:`, `content_type:`, `location:`, `layout:`, `callback:`, or an option of `to_json` | `::String` | the app's `json:` renderer is Action Controller's own, and every `to_json` the process holds ends with a String; else `untyped` |
| `plain:` or `html:` with a `::String`, or `body:` with a `::String?`, and no `layout:` | `::String` | always: it reaches no template |
| a template name, `action:`, `template:`, `partial:`, or a text with a `layout:` | `::String` | every template under the view paths ends with a String, and no helper may write the view's buffer; else `untyped` |
| anything else | `untyped` | |

Where some template does not end with a String, `%{controller}#render` has the same overloads for each controller that the booted app lists in `controller_renders`. There the third overload takes a template, `action:`, and `partial:` only by the literals of the files right under the prefixes of the controller and its subclasses, takes no `template:`, and takes `layout:` only as a `::String`, `true`, `false`, `:default`, or `nil`. `SIGFACTORY_CONTROLLER_RENDERS=0` turns it off.

`stream:`, `inline:` (whose text may end with another value), `js:`, `xml:`, a `body:` of another value, a positional Hash, and a keyword splat reach only the last overload.
Where an untyped argument could reach overloads that disagree, sigfactory keeps no type.

## What it stands on

- `AbstractController::Rendering#render` ends with `self.response_body = rendered_body`, so it gives what `render_to_body` made.
- `ActionController::Renderers#render_to_body` gives what a renderer made, else what `ActionController::Rendering#render_to_body` gives: Action View's body, else the value of `plain:`, `html:`, or `body:`, else `" "`.
- `ActionController::Renderers#_render_to_body_with_renderer` returns what the renderer of a given key made, before Action View is asked. The `json:` renderer gives a String it was given, or what `to_json` gives, or a String around it for `callback:`.
- `ActionView::Rendering#render_to_body` gives the rendered template's body, a String.
- `ActionController::Streaming#_render_template` gives a streaming body for `stream: true`.
- `ActionView::Rendering#_normalize_args` keys a String or Symbol argument `template:` when it holds a `/` and `action:` when not, `ActionView::Rendering#_process_render_template_options` looks a template with no `partial:`, `file:`, or `template:` up under `_prefixes`, and `ActionView::PartialRenderer#find_template` looks a partial with no `/` up under the lookup context's prefixes, which `ActionView::ViewPaths#lookup_context` builds from `_prefixes`.
- `ActionView::Layouts#_layout_for_option`, `#_normalize_layout`, `#_default_layout`, and `ActionView::Layouts::ClassMethods#_write_layout_method` look a layout named by a String up under `layouts/`, or by its own name where it matches `/\blayouts/`.
- `controller_renders_conformance.rb` renders `plain:`, `html:`, `json:`, `inline:`, and `body: nil` on a controller of its own, and `:show`, `action: "show"`, and `partial: "row"` on a named controller with a view path of its own that holds `show` under another folder too, and sees a String each time, from the template under the controller's prefix.

## What it assumes

- No module defines `render` ahead of Action Pack's.

The booted app answers whether a renderer was added with `ActionController.add_renderer` under a key an overload takes (`ActionController::Renderers::RENDERERS`, read after Action Controller's base classes load). Where one other than `json:` was, the gem leaves `render` as the skeleton writes it. Where `json:` is another renderer than Action Controller's, only the `json:` overload loses its type.
It also answers whether every template under its controllers' view paths ends with a String (`plain_renders`), and where not, which controllers reach only templates that do: every file under the prefixes of the controller and of each of its subclasses, and every file whose path matches `/\blayouts/` (`controller_renders`).
A template is judged by the Ruby that its registered handler compiles it to, not by its extension, so ERB, Herb, Slim, Haml, Builder, Raw, and Jbuilder pass by the same rule: the last statement is the buffer, the buffer made a String, a literal text, or Jbuilder's `target!` with the body that was read, and nothing in the text returns early, rescues its body, or may write the buffer.

A template ends by reading `@output_buffer`, so a helper it calls can still change what it gives, as `@output_buffer = ["x"]` in a helper does. Both gates fail where a file of the app, or a file that defines a method of a view in a gem other than Action View, names the buffer (`output_buffer`, `raw_buffer`, `OutputBuffer`). They also fail where a file of the app may write it by a name or a text it computes: any such call in a helper, and a call on self inside a block, which may run on a view. `render json:` and a text with no layout read no buffer, so they keep their type.

A `to_json` is read where neither Ruby, the json gem, nor Active Support defines it. It passes where a call with one argument cannot reach it, or where it has no `return` and no rescue and ends with a String literal, another `to_json`, or `JSON.generate`, `JSON.pretty_generate`, or `JSON.dump` of one value.

Both gates also read the app's own Ruby and Rake files at boot, for a name that may move where a render looks a template up:

- A name the text shows. The gates fail where a call, a symbol, a string, or a variable names a method of `ActionView::ViewPaths` or of its `ClassMethods` (but the format and locale details), `lookup_context`, `@_lookup_context`, or a way to change what the lookup context holds.
- A name the text computes, as in `public_send("#{name}=", value)`. Where the literal parts show that no name of the lookup fits, the call counts for nothing. Where one may fit, `controller_renders` lists no controller, and `plain_renders` holds only where every template file in the app's root ends with a String too, since a view path added so is taken to be a folder there.

It assumes that no gem's helper writes the buffer by a name it computes, that no code outside a helper calls a view by a name it computes with a value, that a handler compiles a file to the same Ruby each time, that no gem adds a view path to a controller or changes its lookup context after the app booted, that a view path a file of the app adds by a computed name is a folder of the app's root outside `node_modules`, `tmp`, `log`, and `storage`, and that no layout method or Proc gives a template object of its own in place of a name.

## What Lean proves

`ControllerRenders.lean` models the chain for every application: a renderer's value, Action View's body, and the value of `plain:`, `html:`, or `body:`, each taken with Ruby's `||`, the statements that may raise before each method's end, and any number of forwarders around Abstract Controller's `render`.

- `render_gives_a_string`: a render that returns gives a String, under the hypothesis that each of the three sources is a String, nil, or false. The keys of the overloads that give a String give that hypothesis: `json:` is the one renderer's key, and Action Controller's own renderer gives a String for it, there is no `stream:` or `inline:`, and `plain:`, `html:`, and `body:` take Strings.
- `a_stream_breaks_it` and `a_body_of_another_value_breaks_it`: a streamed render, and a `body:` that is not a String, give another value, so the hypothesis cannot be dropped.
- `render_gives_what_it_assigned` and `forwards_give_the_inner_result`: the result is the body `render` assigned, through every forwarder.
- `agrees_sound`: the checker that `certify` asks about one run holds each observed render to a String that is the response's body.
