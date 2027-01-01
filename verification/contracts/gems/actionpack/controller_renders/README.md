# Controller renders

A controller’s `render` returns the body it assigns to the response.
The type has two overloads: the first, for a render that passes only the options listed below, gives `::String`; the second, for any other render, gives `untyped`. The gem lists what it still takes for true (`sigfactory assumed`).

## What the gem writes

- `ActionController::Instrumentation#render`: `(?(::String | ::Symbol) template, ...) -> ::String`, whose keywords are `action:`, `template:`, `partial:`, `layout:`, `status:`, `formats:`, `content_type:`, `locals:`, `location:`, and `plain:` and `html:` with a `::String`, and `body:` with a `::String?`; and `(*untyped, **untyped) -> untyped`.
- `%{controller}#render`, for each controller the booted app lists in `controller_renders` (only where some template does not end with its buffer): the same two overloads, but the first takes a template, `action:`, and `partial:` only by the literals of the files right under the prefixes of the controller and its subclasses, takes no `template:`, and takes `layout:` only as a `::String`, `true`, `false`, `:default`, or `nil`.
- `template:` can take an object with its own `render` method, even a subclass of String. Its result reaches the controller unchanged when there is no layout. Only literal paths of checked templates take the String overload. All other values take the untyped overload. The renderer gate still checks `template:` because Rails normalizes a positional path to this key.
- `stream:`, `inline:` (whose text may end with another value), `json:`, `js:`, `xml:`, a `body:` of another value, a positional Hash, and a keyword splat reach only the second overload. Where an untyped argument could reach either, sigfactory keeps no type, since the two overloads disagree.

## What it stands on

- `AbstractController::Rendering#render` ends with `self.response_body = rendered_body`, so it gives what `render_to_body` made.
- `ActionController::Renderers#render_to_body` gives what a renderer made, else what `ActionController::Rendering#render_to_body` gives: Action View's body, else the value of `plain:`, `html:`, or `body:`, else `" "`.
- `ActionView::Rendering#render_to_body` returns the template’s body. A template object can supply its own body, including an Array.
- `ActionController::Streaming#_render_template` gives a streaming body for `stream: true`.
- `ActionView::Rendering#_normalize_args` keys a String or Symbol argument `template:` when it holds a `/` and `action:` when not, `ActionView::Rendering#_process_render_template_options` looks a template with no `partial:`, `file:`, or `template:` up under `_prefixes`, and `ActionView::PartialRenderer#find_template` looks a partial with no `/` up under the lookup context's prefixes, which `ActionView::ViewPaths#lookup_context` builds from `_prefixes`.
- `ActionView::Layouts#_layout_for_option`, `#_normalize_layout`, `#_default_layout`, and `ActionView::Layouts::ClassMethods#_write_layout_method` look a layout named by a String up under `layouts/`, or by its own name where it matches `/\blayouts/`.
- `controller_renders_conformance.rb` renders `plain:`, `html:`, `json:`, `inline:`, and `body: nil` on a controller of its own, and `:show`, `action: "show"`, and `partial: "row"` on a named controller with a view path of its own that holds `show` under another folder too, and sees a String each time, from the template under the controller's prefix.

## What it assumes

- Positional paths and the result of converting `action:` to a string are ordinary template names. A string with its own `render` method can also act as a template object.

- No module defines `render` ahead of Action Pack's.

The booted app answers whether a renderer was added with `ActionController.add_renderer` under a key the first overload takes (`ActionController::Renderers::RENDERERS`, read after Action Controller's base classes load). Where one was, the gem leaves `render` as the skeleton writes it.
It also answers whether every template under its controllers' view paths ends with its buffer (`plain_renders`), and where not, which controllers reach only templates that do: every file under the prefixes of the controller and of each of its subclasses, and every file whose path matches `/\blayouts/` (`controller_renders`).
Both gates also read the app's own Ruby and Rake files at boot, and hold only where none of them names a method of `ActionView::ViewPaths` or of its `ClassMethods` (`view_paths=`, `prepend_view_path`, `append_view_path`, `_prefixes`, and the rest, as the booted Action View defines them, but the format and locale details its lookup context answers), `lookup_context`, `@_lookup_context`, or a way to move what the lookup context holds (`prefixes`, `append_view_paths`, `prepend_view_paths`, and their variables, since a send with no argument may hand the lookup context on), as a call, a symbol, a string, or a variable, and none may send a name it computes (`send`, `public_send`, or `try` with a name that is no plain literal and an argument after it, as every method that moves the lookup takes one; `method`, `define_method`, `instance_variable_set`, and the like with such a name; or `eval` and `class_eval` with a text). Any of these may move where a render looks a template up after boot. A call a class body runs counts too: the list is an allowlist.
A template ends by reading `@output_buffer`, so a helper it calls can still change what the render gives: `@output_buffer = ["x"]` in a helper makes Rails 8.1 return the Array. Both gates fail where a file of the app, or a gem's file that defines a method the app's views answer, names the buffer (`output_buffer`, `raw_buffer`, `OutputBuffer`), and where a file of the app sends a name it computes, names a method that sends or writes by a symbol or a string (`send(:instance_variable_set, name, value)`), or hands `assign` or `render(assigns:)` a hash whose keys its text does not give. Action View's own files are read as reviewed.

It assumes that no gem's helper writes the buffer by a name it computes, that no gem adds a view path to a controller or changes its lookup context after the app booted, and that no layout method or Proc gives a template object of its own in place of a name.

## What Lean proves

`ControllerRenders.lean` models the chain for every application: a renderer's value, Action View's body, and the value of `plain:`, `html:`, or `body:`, each taken with Ruby's `||`, the statements that may raise before each method's end, and any number of forwarders around Abstract Controller's `render`.

- `render_gives_a_string`: a render that returns gives a String, under the hypothesis that each of the three sources is a String, nil, or false. The first overload's keys give that hypothesis: no renderer's key, no `stream:` or `inline:`, and Strings for `plain:`, `html:`, and `body:`.
- `a_stream_breaks_it` and `a_body_of_another_value_breaks_it`: a streamed render, and a `body:` that is not a String, give another value, so the hypothesis cannot be dropped.
- `render_gives_what_it_assigned` and `forwards_give_the_inner_result`: the result is the body `render` assigned, through every forwarder.
- `agrees_sound`: the checker that `certify` asks about one run holds each observed render to a String that is the response's body.
