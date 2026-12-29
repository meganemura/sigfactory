# Number texts

What `number_to_currency(order.total)` and `number_with_delimiter(orders.count)` give in a view.

| the value | the result |
| --- | --- |
| `nil` or `false` | `nil` |
| an Integer, a Float, a BigDecimal, a Rational, or a String that Ruby reads as a number | a String that is `html_safe?` |
| another String | a String that is `html_safe?` only where the value was |
| another String, with `raise: true` | the call raises `InvalidNumberError` |

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it, so both calls stay `untyped` in an app.
An object of the app's may answer `to_d` and `to_s` in its own way, and the converter may give such a value back as it is, so a type would need an overload for each class above.
What is here is the model that such a type would stand on, and the calls that hold it to Action View.

## What it stands on

- Both helpers are one call of `delegate_number_helper_method`, which returns where the value is nil or false, and else hands the text of Active Support's converter to `wrap_with_output_safety_handling`. That marks the text as safe where `Float(value, exception: false)` reads a number, or where the value says that it is safe.
- The converter of the currency ends with `gsub` on the format, and the one of the delimiter with `join`. The second gives a text from which BigDecimal reads no number back as it is.
- `number_texts_conformance.rb` calls both on a view of its own, with Rails' formats and with those of a locale of its own.

## What Lean proves

- `nil_only_for_none`: a call gives nil for an absent value and for no other.
- `a_number_is_safe` and `words_stay_unmarked`: the text of a number is marked as safe, and words that nobody marked are not, so the view escapes them.
- `the_format_is_free`: the format, the locale, and the options decide what the text says, and not its class.
- `agrees_sound`: the checker that `certify` asks about one run holds each result to the model's.

## What it assumes

- The model speaks of the two helpers with the options of the conformance (none, `locale:` with a locale that the app has, `raise: true`), and `unit:` with a String in UTF-8. Of any other option, state, adapter, or type of value it says nothing.
- The value is one of the table, and a String is in UTF-8 and valid in it: one with invalid bytes, and one in UTF-16, raise. `number_with_delimiter` gives `true` and a Symbol back as they are, which the conformance holds; of other values, as a Time, the contract says nothing.
- The formats of a locale are Strings, and its other settings for numbers are as in the locale file of Rails: `significant` is false and a `precision` is not below 0. With `significant: true`, `number_to_currency` raises for infinity and NaN.
