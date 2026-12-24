# Handed values

A method of an app often does one thing with a parameter: it hands it to a method of Rails, as `def sanitize_content(content) = sanitize(content)` does. This contract says what nine methods of Rails ask of the value they are handed. The gem types such a parameter by it. That is a claim about the callers of the method, and no value gains a type from it.

| Method | Place | What every run that comes back asked |
| --- | --- | --- |
| `sanitize` in a view | the text | `empty?`, but for nil and false, which give nil |
| `render` in a controller | `status:` | a Symbol, or `to_i`, but for nil and false |
| `send_file` | the path | a String, or `to_path`, or `to_str` |
| `image_tag` | the options | `symbolize_keys` |
| `dom_id` | the record | a Class, or `to_model`, or `to_key` |
| `ActiveSupport::MessageVerifier#verify`, `find_signed!` | the message | `valid_encoding?`, `length`, and `[]` |
| `file_field_tag` | the name | nothing that some object lacks: `to_s` |
| the helper of a named route | each argument | `to_param`; nil, true, and false raise, since what theirs gives is empty |
| the helper of a named route | `anchor:` | nothing that some object lacks: `to_param` |

`sanitize` does not ask for a String: it gives an empty value back as it is, whatever its class.

## What it stands on

- `actionpack`: a route helper hands its arguments to `UrlHelper#call`, which calls `to_param` on each, by its short way or by the general one. The general way also compares a part with the one of the current request and calls `to_s` on a part named `controller` or `action`. `render` hands the status to `Rack::Utils.status_code`, and `send_file` asks `File.file?` first.
- `actionview`, `rails-html-sanitizer`, `rack`: the bodies that the table's words come from.
- `activesupport` and `activerecord`: `verify` reads a message with the three calls, and every other end of it raises. A verifier with older secrets hands the same message to each of them.
- `handed_values_conformance.rb` hands each method a value that answers all that its row names, one that lacks a name, nil, false, and an object with nothing of its own. A call that lacks a name never comes back.

## Boundary

- An app can put its own sanitizer into a view class and its own verifier into a model. The booted app says whether some class holds one that is not Rails' own (`Facts#other_holders`), and the row of that method goes.
- The helper that `direct` makes runs a block of the app's own, so it has no row. The booted app says which helpers are those of named routes (`Facts#named_route_helpers`), and a name that another module answers has none either.
- `redirect_to`, `link_to`, and `button_to` take a String, a Hash, a list, a class, a symbol, or a record, and with `resolve` in the routes an object of any class, so they have no row.
- `find_by_token_for` has none: it reads the token in a method that Rails defines inside a `Struct.new` block, and the gem cannot ask an app which body it holds there.
- `mail to:` keeps its value and reads it later, `perform_later` asks serializers that an app adds to, and `number_with_delimiter` gives back a value that is no number. No row says so much of them.
- `HandedValues.lean` proves for every row that a run which made its calls comes back only for a value that the row takes (`comes_back_only_for_the_taken`), and that a row with no name takes every object (`any_takes_every_object`). It holds what the conformance saw to the rows.
- The booted app says which body a name runs first. `ActiveSupport::MessageVerifier#read_message` runs behind `Rotator`'s, and the `html_escape` that calls `to_s` runs by its alias, so the gem takes for granted that no code writes these two again, and the reviewed list holds their bodies.
