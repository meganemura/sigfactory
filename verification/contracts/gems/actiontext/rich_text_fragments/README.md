# Fragments of rich text

What `ActionText::Fragment.wrap(html)`, an edit of a fragment, and `message.body.body.fragment` give.

| Method | Type |
| --- | --- |
| `ActionText::Fragment.wrap`, `.from_html` | `(untyped) -> ::ActionText::Fragment` |
| `ActionText::Fragment#update` | `() { (untyped) -> untyped } -> ::ActionText::Fragment` |
| `ActionText::Fragment#replace` | `(untyped) { (untyped) -> untyped } -> ::ActionText::Fragment` |
| `ActionText::Content#fragment` | `() -> ::ActionText::Fragment` |

## Why each body gives that

`wrap` gives back a value that is a fragment and makes one of any other value.
`update` makes a new fragment of the copy that its block changed, whatever the block gives, and `replace` is an `update`.
A content writes `@fragment` in `initialize` alone: with `wrap`, or with a list of steps that each end with `wrap(...).update { ... }`.
`RichTextFragments.lean` has the steps: `canonical_gives_a_fragment` says that the last one makes a fragment, whatever the content was given.

## Where it stays untyped

- Code of the app answers one of these methods, a step of the content, or `new` of a fragment ahead of these bodies, on a class below or on the object of a class.
- A text of the app writes `@fragment` on a content.
- `find_all` and `to_html` are not here: they give what a method of Nokogiri's that is written in C gives, and no body shows it.
