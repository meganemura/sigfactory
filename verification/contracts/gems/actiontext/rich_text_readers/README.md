# Readers of has_rich_text

What a model with `has_rich_text :body` reads: `message.body` and `message.body?`.

| Method | Type |
| --- | --- |
| `<name>` | `() -> (::ActionText::RichText & ::ActionText::RichText::_Unsaved)`, or the same of `::ActionText::EncryptedRichText` with `encrypted: true`. The first read builds a record with no row, on a saved model too |
| `<name>?` | `() -> bool` |

## Why each body gives that

`has_rich_text` writes both methods on the model and declares the has_one `rich_text_<name>` that they read.
The reader is `rich_text_<name> || build_rich_text_<name>`, so it gives the stored text or a new one, and never nil.
The predicate is `present?` of the stored one, which ends with `!blank?`.
`RichTextReaders.lean` has both.

The booted app names each value of the template (Reflect's `rich_texts`): the model, the name, and the class of the has_one's records, where Active Record's own methods still read and build it.

## Where it stays untyped

- The app defines the reader, `rich_text_<name>`, or `build_rich_text_<name>` itself, on any class.
- For the predicate, a text of the app defines a `present?`.
- The model that `has_rich_text` ran on has no table, as an abstract class has none.
