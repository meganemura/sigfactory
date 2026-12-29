# HTML results

What Action View's helpers that build HTML give: `link_to("Order", order)`, `image_tag("logo.png")`, `content_tag(:p, "Paid")`, `tag.p("Paid")`, `"<br>".html_safe`.

Without this contract each of them is untyped, so a helper of an app that ends with one has an untyped result, and so has every helper that calls it.

## The rule

A method of the list gives `::ActiveSupport::SafeBuffer`, or raises. SafeBuffer is a subclass of String, so a caller that needs a String takes it.

It holds since each body ends in one of three ways, and in no other:

1. It ends with `html_safe` on a String. Active Support defines `String#html_safe` as `ActiveSupport::SafeBuffer.new(self)`. The receiver is a string literal, but in `raw` and `safe_join`, where it is what `to_s` or `join` gives: a subclass of String may answer `html_safe` with a body of its own there.
2. It ends with a call, on itself, of another method of the list.
3. It adds to such a value: `SafeBuffer#+` is `dup.concat(other)`, and `concat`, `<<`, and `safe_concat` give the buffer itself.

| method | how it ends | type |
|---|---|---|
| `String#html_safe` | `ActiveSupport::SafeBuffer.new(self)` | `() -> SafeBuffer` |
| `TagHelper#tag` with a name | 1 | `SafeBuffer` |
| `TagHelper#tag` with no argument | `@tag_builder \|\|= TagBuilder.new(self)` | `TagBuilder` |
| `TagBuilder#div`, `#br`, and each other element | `tag_string(...)` or `self_closing_tag_string(...)`, which are 2 and 1 | `SafeBuffer` |
| `TagBuilder#price_list`, and each other name that the checked files call on `tag` | `method_missing`: `tag_string(...)`, which is 2 | `SafeBuffer` |
| `TagHelper#content_tag` | `tag_builder.content_tag_string(...)`, which is 1 | `SafeBuffer` |
| `UrlHelper#link_to`, `NavigationHelper#link_to` | `content_tag("a", ...)` | `SafeBuffer` |
| `UrlHelper#button_to` | `prevent_content_exfiltration(content_tag("form", ...))` | `SafeBuffer` |
| `NavigationHelper#button_to` | `form_tag(...) { ... }`, whose `form_tag_with_body` is 3 | `SafeBuffer` |
| `FormTagHelper#button_tag` | `content_tag(:button, ...)` | `SafeBuffer` |
| `AssetTagHelper#image_tag` | `tag("img", options)` | `SafeBuffer` |
| `OutputSafetyHelper#raw` of a String, Symbol, number, boolean, or nil | `stringish.to_s.html_safe` | `SafeBuffer` |
| `OutputSafetyHelper#safe_join` of an Array | `array.flatten.map! { ... }.join(sep).html_safe` | `SafeBuffer` |
| `FormHelper#form_with` | `form_tag_with_body` or `form_tag_html`, which are 3 | `SafeBuffer` |

Rails 8.2 moves `link_to` and `button_to` from `UrlHelper` to `NavigationHelper`. An app holds one of the two, and its type stands on the body in that module (`part: :navigation`).

`tag`, `raw`, and `safe_join` have an overload that gives untyped. `tag(name)` with a name that may be nil gives either value, so it stays untyped. So do `raw` of an object, whose `to_s` the app may define, and `safe_join` of a value that may be no Array.

Left out, since each can give nil or another value: `capture`, `sanitize`, `link_to_if`, `concat`, `cache`.

Each of `content_tag`, an element of `tag`, `link_to`, and `button_to` escapes the text it is given as its content, and `image_tag` its `alt`, unless that text is `html_safe?`. Two can be told not to: `content_tag(:p, text, nil, false)`, and an element of `tag` with `escape: false`. The type does not say so, and the conformance holds it.

### The elements of `tag`

Action View makes the method of each element from text, all of them in one `class_eval`, so no def in its file shows one. The booted app reads the compiled code of each method instead. An element has a type where its code returns what `tag_string` or `self_closing_tag_string` of the builder gives, on every way out, and calls nothing else. On Rails 8.1 and on its main branch, that is each of the 128 elements.

The builder has no method for a name that HTML does not have, and its `method_missing` writes the element. The gem declares each such name that a checked file calls on `tag`, read from the text on each run, but for one that the builder or every object has a method of. Such a name has a type only where `tag` itself has one.

An element takes any arguments. Ruby lets `tag.div("Paid", "data-id" => 1)`, `tag.div(*parts)`, and `tag.div(...)` run, and a checker refuses some of them where the parameters have names.

`method_missing` of the builder answers any other name, as `tag.order_card` calls it. No signature declares such a name on its own, so sigfactory declares the ones the app's code calls, untyped, and says nothing of a name it cannot find on the builder. A name that every object answers, such as `public_send`, stays Object's method.

## When the type goes away

1. A body on the way is not one that somebody read: `sigfactory untyped` says which.
2. Something answers a name of the list, or a name a body calls on itself (`tag`, `content_tag`, `tag_builder`, `content_tag_string`, `tag_string`, `form_tag_html`, `form_tag_with_body`, `prevent_content_exfiltration`), ahead of the library's def: a helper of the app, a module of a gem, a def on the view class. The booted app says so, and the checked code is asked on each run for a body that comes later: a def of the name, or one in a module that is mixed in later.
3. The app writes `@tag_builder` on an object that has TagHelper.
4. Something else answers `new` for SafeBuffer or TagBuilder (`makes:`). A text of the app that names `tag` as a symbol or a string takes the type of `tag` away too, since a call may define a method by it. One use does not: `delegate :tag, to: :helpers` in the body of a class, which gives that class a method of its own and touches no view.
5. For `raw` and `safe_join`, a class of the checked code answers `html_safe` with a body of its own, since the text may be of such a subclass of String: `raw` takes one, and the `join` of a subclass of Array may give one.

The booted app names each module it holds ahead of the library's def, with the classes that hold it. A module that stands ahead only in classes that no signature names answers no call the checker reads, so it takes no type away. Action View needs this: it includes a module with a `content_tag` of its own in the objects that build its form fields, and no view is one of them.

## What it takes for granted

- A subclass of String gives a String from `to_s`, and a subclass of Array an Array from `flatten` and a String from `join`.
- The one premise on a library's values: no code replaces them in a way that hides the name of what it writes.

## What an app sees

A result that was untyped is a SafeBuffer, so the checker now looks at what the code calls on it. A misspelled method on it is reported. SafeBuffer defines many methods of String again, such as `strip`, `gsub`, and `upcase`. This contract types `+`, `concat`, `safe_concat`, `html_safe?`, and `to_s`; the others are untyped on a buffer, since a body of SafeBuffer's own answers them and nobody has read it.
