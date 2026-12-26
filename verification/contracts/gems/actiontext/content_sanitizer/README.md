# The sanitizer of Action Text

| Method | Type |
| --- | --- |
| `ActionText::ContentHelper.sanitizer` | `() -> (::Rails::HTML4::SafeListSanitizer \| ::Rails::HTML5::SafeListSanitizer)` |

## Why it gives that

`mattr_accessor` makes the reader, which gives the class variable `@@sanitizer`.
The file writes the HTML 4 vendor's safe list sanitizer there.
Once Action View loads, the engine writes the one of the vendor that `config.action_text.sanitizer_vendor` names.
So a read before that and one after it can give two classes, and the type holds both.
`ContentSanitizer.lean` has the writes in any order.

The booted app says which object the variable holds after Action View has loaded (Reflect's `content_sanitizer`).

## Where it stays untyped

- The configured vendor gives an object of another class, or something put a method or a module on the object.
- A text of the app writes `@@sanitizer`, spells `class_variable_set`, or calls `sanitizer=`.
- Loofah has no HTML 5 parser, as on JRuby, so the second class is not there.
