# Elements of the tag builder

What an element of Action View's tag builder asks of an attribute: `tag.div(title: value)`, `tag.br(**options)`, `tag.price_list(id: 1)`.

## What it writes

No signature. A parameter that a method only hands to an element as an attribute takes any value, so sigfactory writes `**top options` where `def badge(**options) = tag.span(**options)` left `**untyped`.
Where code of the method calls `to_s` on the value, or the builder does, a value of `BasicObject` may be refused, and the parameter is counted with the ones that take any object.

`TagBuilder#*` stands for each element, since the builder answers any name. The gem says which call is one: a call on `tag` with no argument, where the checker resolves that `tag` to `ActionView::Helpers::TagHelper#tag`, by a name that no object answers, and that no text of the app gives the builder. A text that may put another body in place of one of the methods below, or of `ERB::Util.unwrapped_html_escape`, settles no element.

The content (`tag.div(value)`) is not part of it: Rails after 8.1 calls `+` on it when a block is given.

## What it stands on

- The marker lines of `stands_on` in the locked actionview: `tag` gives the builder, each way to an element (a defined one, a void one, a self-closing one, and any other name) hands its options to `tag_options`, and the writers of an attribute there ask a value its class, whether it is nil, true, blank, or a list, `to_json` under `data`, and `to_s`.
- `safe_join`, which writes a list of values. It is a method of the view, so a definition of the app's takes the type away (`calls:`).
- `tag_elements_conformance.rb` hands two objects that answer only what every object answers, and one that answers nothing, to one element of each kind at each kind of attribute, on the app's own Rails.

## Why it is right

`TagElements.lean` models the ways from an element to an attribute, by the methods each asks of the value. `every_place_takes_every_object` says that a value that answers what every object answers comes back from every place, and the certificate holds what the conformance saw to the model.
`tag_elements_certificate_test.rb` shows that Lean refuses a report with one changed observation.
