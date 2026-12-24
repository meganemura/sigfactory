# Turbo elements

What Turbo's helpers that write an element of its own give: `turbo_frame_tag`, `turbo_stream_action_tag`, `turbo_stream_refresh_tag`, and `turbo_stream_from` give an `ActiveSupport::SafeBuffer`.

## Why it is right

- Each body ends with a call such as `tag.turbo_frame(...)`. HTML names no such element, so Action View's builder answers in `method_missing`, which gives what `tag_string` gives: `html_safe` of a text. No branch gives anything else. `turbo_stream_refresh_tag` ends with `turbo_stream_action_tag`.
- A call that fails, as `turbo_stream_from` with blank streams does, gives no value.
- `TurboElements.lean` models each way through the bodies, and `turbo_elements_conformance.rb` runs them with the helpers of the locked turbo-rails on the locked Action View.

## What takes the types away

A def of the element's name (`turbo_frame`, `turbo_stream`, `turbo_cable_stream_source`), of `tag`, `tag_builder`, `method_missing`, `tag_string`, `content_tag_string`, or `html_safe` anywhere in the app's code, and a write of `@tag_builder`.

## What it assumes

No gem gives the tag builder, or every object, a method of the element's name.
