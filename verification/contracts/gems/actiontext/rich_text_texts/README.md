# The text of a rich text record

`message.content.to_plain_text`, where `content` is a `has_rich_text` of the model, gives a String.

## Why

The body of the method is `body&.to_plain_text.to_s`.
`body` is a content or nil ([rich_text_contents](../rich_text_contents/README.md)), and the text of a content is a String ([plain_text](../plain_text/README.md)).
`to_s` gives that String, and `""` for nil: `text_is_a_string` in `RichTextTexts.lean`.

## Where it stays untyped

- Where the text of a content does, as an app with a `plain_text_for_<name>_node` of its own.
- A text of the app answers `body` or `to_plain_text` on `ActionText::RichText`.
