# Text results

What `truncate(order.note)`, `pluralize(count, "order")`, `simple_format(order.note)`, and `time_ago_in_words(order.created_at)` give in a view.

| the call | the result |
| --- | --- |
| `truncate(text)` | a String that is `html_safe?`, with `escape: false` too; `nil` for `nil` or `false` |
| `simple_format(text)` | a String that is `html_safe?`; an empty paragraph for `nil` |
| `pluralize(count, word)` | a String that is not `html_safe?`, also where the word is; `0` stands for a count of `nil` |
| `time_ago_in_words(time)` | the words of the locale: a String that is not `html_safe?` |

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it, so the four calls stay `untyped` in an app.
`truncate` calls `truncate` of the value it is handed, which an object of the app's may answer in its own way, and `time_ago_in_words` gives whatever the locale file holds.
What is here is the model that such types would stand on, and the calls that hold it to Action View.

`String#truncate` and `String#pluralize` are other methods: the contract [made_texts](../../activesupport/made_texts/README.md) types them.

## What it stands on

- `truncate` ends with its content, which `html_escape` or `html_safe` made, inside `if text`. A block adds to it with `<<`, which gives the same text.
- `simple_format` ends with `content_tag`, or with `html_safe` on the joined elements.
- `pluralize` ends with a String literal.
- `time_ago_in_words` ends with `distance_of_time_in_words`, each branch of which ends with a translation.
- `text_results_conformance.rb` calls the four on a view of its own.

## What Lean proves

- `truncate_gives_nil_only_for_none` and `truncate_is_safe`: truncate gives nil where there is no text and nowhere else, and a safe text otherwise, whatever the options and the block are.
- `simple_format_is_safe`: for any number of paragraphs.
- `time_ago_hands_on_the_words`: the result is what the locale holds, so a type of it stands on the locale files.
- `agrees_sound`: the checker that `certify` asks about one run holds each result to the model's.

## What it assumes

- The model speaks of the four helpers with the arguments of the table and the options that the conformance gives them. Of any other option, state, adapter, or type of value it says nothing.
- The words of a locale are Strings, with every plural form that it asks for. For an entry with no form for 1, I18n raises for one minute.
- The texts that the helpers are handed, and what the block of `truncate` gives, are Strings in UTF-8 and valid in it. `simple_format`, and `pluralize` where it makes the plural of the word itself, raise for one with an invalid byte.
- The count of `pluralize` is an Integer, a String, or `nil`, and the time of `time_ago_in_words` a time.
