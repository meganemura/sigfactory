# Captured HTML

What two helpers of a view give:

- `capture { ... }`: an `ActiveSupport::SafeBuffer`, or nil.
- `sanitize(html, options)`: an `ActiveSupport::SafeBuffer`, or nil for nil.

## Why it is right

- `capture` ends with a `case`: an output buffer gives its `to_s`, a safe buffer itself, another String what `ERB::Util.html_escape` gives, and every other value nil. So nothing else comes out, whatever the block does and whatever `@output_buffer` holds.
- `sanitize` ends with `&.html_safe` on what the sanitizer gave. A text gives a safe buffer.
- `CapturedHtml.lean` models both bodies, and `captured_html_conformance.rb` runs each way through them on the installed Action View.

## What takes the types away

A def of `capture`, `sanitize`, `html_escape`, or `OutputBuffer#to_s` in the app's code, and of `html_safe` on a String. For `sanitize`, a def of `html_safe` anywhere: the app may give a view a sanitizer of its own, which may give an object that is no text.

## What it assumes

The sanitizer that a gem gives a view answers with a text or nil.
