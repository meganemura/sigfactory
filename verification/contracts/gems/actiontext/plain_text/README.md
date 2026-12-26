# Plain text

What `message.body.to_plain_text` gives: a rich text without its markup.

| Method | Type |
| --- | --- |
| `ActionText::Content#to_plain_text` | `() -> ::String` |
| `ActionText::Fragment#to_plain_text` | `() -> ::String` |

## Why each body gives that

`Content#to_plain_text` puts the text of each attachment in the document and asks the fragment that holds the document for its text.
The fragment runs one rule for each node, the children first, and ends with `text.chomp("")` on the text of the whole.
`chomp` gives a String for a String, and a value of another class has none, so the call raises.
The fragment keeps the text in `@plain_text`, and only that body writes it.

## Where it stays untyped

- The booted app defines a `plain_text_for_<name>_node` that is not in Action Text's own file, or a text of the app spells one. Action Text calls it by its name.
- A class of the app answers `to_plain_text` or `render_attachments` ahead of these bodies, or the app writes `@plain_text` on a fragment.
