# Record ids

`dom_id(order)` and `dom_id(order, :edit)`, in a view or in any class that includes `ActionView::RecordIdentifier`.

## What the gem ships

`dom_id` gives a `String` (`gives`).
`dom_class` beside it gets no type: with no prefix it gives the `param_key` of the model's name, which a model may choose.

## What it stands on

- The marker lines of `stands_on` in the locked Action View. Where the record has a key, the body ends with a text with interpolation. Elsewhere it calls `dom_class` with the prefix or `"new"`, and `dom_class` ends with such a text whenever it gets a prefix.
- `record_ids_conformance.rb` calls `dom_id` for a saved record, a new one, a class, and a model whose name is no String, with a prefix and without.

An application that gives `dom_id` or `dom_class` another body takes the type away.

## What it assumes

- `ActionView::RecordIdentifier::NEW` holds Action View's own text.

## What Lean proves

- `dom_id_gives_a_text`: for every key, prefix, and name.
- `dom_class_hands_on_the_name`: with no prefix, `dom_class` gives whatever the model chose.
- `agrees_sound`: the checker that `certify` asks about takes a run only where each call gave a String.
