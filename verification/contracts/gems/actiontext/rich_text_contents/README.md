# The body of a rich text

What a serialized column reads whose coder is `ActionText::Content`, as `message.body.body` does: an `ActionText::Content`, or nil.

## Why

A read hands the stored text to the coder's `load`, which is `new(content) if content`.
A write is cast as `deserialize(serialize(value))`, so a text, a content, or any other value goes through the same `load` before a reader sees it.
`RichTextContents.lean` has both ways: `read_gives_a_content_or_nil` and `cast_gives_nil_for_nil_alone`.

The gem writes the type on the reader of each column where the booted app holds `ActionText::Content` itself as the coder, with the `load` of Action Text's own file.

## Where it stays untyped

- The coder is another object, or the column's `type:` wraps it.
- Code of the app that runs after the boot may answer `load`, `new`, or a step of the cast ahead of these bodies.
