# The key that a controller test puts into the path

A test below `ActionController::TestCase` hands its action the segments of the path with no router, and Rails calls `to_param` on each part of a list there and keeps the list. So `params[:id]` is a String only where every such test hands one value.

A rule takes a call by the name of a column for a String when each model that has the column reads it as a String. `run.rb` boots a copy of the shop with a controller, a key, and a test for each form, says what the action read, and compares it with the type written for `@code = params[:key]`.

The receiver of the call is what goes wrong. The rule asks the name of the call only, and an object of a library answers the name of a column too:

| form | the test hands | the action read | the rule wrote |
| --- | --- | --- | --- |
| `column_of_local` | `buyer.name` | `"Ada"` | `::String` |
| `mail_to` | `Mail.new(...).to`, beside a column `to` | `["a@example.com"]` | `::String`, wrong |
| `mail_cc` | the same with `cc` | `["a@example.com"]` | `::String`, wrong |
| `hash_values` | `{ a: "b" }.values`, beside a column `values` | `["b"]` | `::String`, wrong |

Before the rule all three were untyped, and so was `column_of_local`. A table of sent mails has the columns `to` and `cc`, and its test reads `ActionMailer::Base.deliveries.last.to` in the same breath, so the case is not a made-up one.

The type is right where the receiver is shown to be a record: a fixture reader, a `create!`, `find`, `first`, or `last` on the constant of a model that has the column, or a name whose every value is one of these.

`records.rb CHECKOUT FORM` gives the String column of a fixture (`customers(:ada).to`) as the key, one booted shop a form, with what may answer the reader of the fixture or the column in its place. At f0110ff57 a method of the model that reads its own reader (`def slug = to` beside `def to = [super]`) was wrong. At 6a979d944 none is.
