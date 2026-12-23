# HTML results

What Action View's helpers that build HTML give: `link_to("Order", order)`, `image_tag("logo.png")`, `tag.div("Paid")`, `"<br>".html_safe`.

Today each of them is untyped, so a helper of an app that ends with one has an untyped result, and so has every helper that calls it.

## The rule

A method of the list gives `::ActiveSupport::SafeBuffer`, or raises. SafeBuffer is a subclass of String, so a caller that needs a String takes it.

It holds since each body ends in one of three ways, and in no other:

1. It ends with `"...".html_safe`, where the receiver is a string literal. Active Support defines `String#html_safe` as `ActiveSupport::SafeBuffer.new(self)`.
2. It ends with a call, on itself, of another method of the list.
3. It adds to such a value: `SafeBuffer#+` is `dup.concat(other)`, and `concat`, `<<`, and `safe_concat` give the buffer itself.

| method | how it ends | type |
|---|---|---|
| `String#html_safe` | `ActiveSupport::SafeBuffer.new(self)` | `() -> SafeBuffer` |
| `TagHelper#tag` with a name | 1 | `SafeBuffer` |
| `TagHelper#tag` with no argument, or nil | `@tag_builder \|\|= TagBuilder.new(self)` | `TagBuilder` |
| `TagHelper#content_tag` | `tag_builder.content_tag_string(...)`, which is 1 | `SafeBuffer` |
| `UrlHelper#link_to`, `NavigationHelper#link_to` | `content_tag("a", ...)` | `SafeBuffer` |
| `UrlHelper#button_to`, `NavigationHelper#button_to` | `prevent_content_exfiltration(content_tag("form", ...))` | `SafeBuffer` |
| `AssetTagHelper#image_tag` | `tag("img", options)` | `SafeBuffer` |
| `OutputSafetyHelper#raw` | `stringish.to_s.html_safe` | `SafeBuffer` |
| `OutputSafetyHelper#safe_join` of an Array | `array.flatten.map! { ... }.join(sep).html_safe` | `SafeBuffer` |
| `FormHelper#form_with` | `form_tag_with_body` or `form_tag_html`, which are 3 | `SafeBuffer` |
| `TagBuilder#div` and the other elements Action View defines | `tag_string` or `self_closing_tag_string`, which are 1 | `SafeBuffer` |

`tag(name)` with a name the checker does not know reaches both overloads, so it stays untyped, as `safe_join` of a value that may be no Array does.

Left out, since each can give nil or another value: `capture`, `sanitize`, `link_to_if`, `concat`, `cache`. An element that no def of the library holds, such as `tag.my_element`, is answered by `TagBuilder#method_missing` and stays untyped.

## When the type goes away

1. A body on the way is not one that somebody read: `sigfactory untyped` says which.
2. Something answers a name of the list, or a name a body calls on itself (`tag`, `content_tag`, `tag_builder`, `form_tag_html`, `form_tag_with_body`, `prevent_content_exfiltration`), ahead of the library's def: a helper of the app, a module of a gem, a def on the view class. The booted app says so, and the checked code is asked on each run for a body that comes later: a def of the name, or one in a module that is mixed in later.
3. The app writes `@tag_builder` on an object that has TagHelper.
4. Something else answers `new` for SafeBuffer or TagBuilder (`makes:`).
5. An element of TagBuilder is not the def that the library's own text wrote, asked by name in the booted app.

## What it takes for granted

- `to_s` gives a String, in `raw`.
- The one premise on a library's values: no code replaces them in a way that hides the name of what it writes.

## What an app sees

A result that was untyped is a SafeBuffer, so the checker now looks at what the code calls on it. A misspelled method on it is reported. SafeBuffer changes some methods of String: `strip`, `gsub`, `upcase`, and others give a plain String, `+`, `*`, and `%` a SafeBuffer, `to_s` itself. The signature of the class says these, else the calls would lose the type that String gives them.
