# Wire values as a closed algebra

A candidate theorem, counted on the 1,645 untyped places, attacked with
small Ruby, and partly proved in Lean. Nothing here is a typing rule of
the gem.

## Statement

If a value enters only through default `JSON.parse`, a JSON body reader,
HTTP parameters, route parameters, cookies, or a JSON column, then it is
a wire value: `nil`, a boolean, a number, a string, an uploaded file, or
an array or map of wire values. Reads that only look up, index, or walk
that value stay inside the same algebra.

The type is wide. It is still narrower than `untyped`, and it is the
most that is known without a schema of the payload.

## Premises

- `JSON.parse` is called with default options: no `create_additions`, no
  `object_class`, and string keys unless the call asks for symbols.
- The application does not write its own objects into a parsed hash, a
  params hash, or a JSON structure.
- Parameter values may be `UploadedFile`, and a JSON request body may
  put `Integer`, `Float`, or a boolean in `params`. Cookies stay strings.
- The json gem and Rails keep those shapes. A later version is a new
  premise.

## Count

`count.rb` reads the table of untyped places. A row counts when `what`
names the call that first lost the type.

| Family | Places |
| --- | --- |
| `JSON.parse` | 72 |
| JSON body | 22 |
| `ActionController::Parameters` | 88 |
| route parameters | 28 |
| cookies | 2 |
| session | 3 |
| JSON column | 8 |
| wire union | 223 |
| `Rails.cache` | 27 |
| `Current.user` | 30 |

57 of the 72 `JSON.parse` places are first lost at one line,
`Import::Archive#json` in Campfire. One library contract there would
carry those 57, if the algebra holds.

`Rails.cache` is left out of the union: a cache read returns whatever
was stored. `Current.user` is a different claim, about one attribute.

Controller instance variables are 118 of the untyped places whose
`file` sits under `app/controllers`; 75 of those already have cause
`library`. A filter-order theorem does not type a write that is
already untyped.

## Attacks

`attack.rb` runs the programs. Default parse stood. These broke a
stronger reading:

- On json 2.21.2, locked by Writebook, CodeTriage, and Lobsters,
  `JSON.parse(..., create_additions: true)` and `JSON.load` revived a
  class named in the text. On json 3.3.0 the keyword is gone and
  default `JSON.load` left a Hash.
- `object_class: OpenStruct` left the Hash class.
- Writing an application object into a parsed hash left the algebra.
- `symbolize_names: true` made keys into symbols. One CodeTriage call
  does this. A search of the four pinned trees found no
  `create_additions` and no `object_class` in those applications' own
  Ruby.
- The candidate "params values are only String, Array, Hash, or nil"
  is false: a JSON body can put Integer and true there, and a file
  field is not a String.
- `Array#to_i` raises, so a conversion rule needs the receiver to be
  a String.
- A cache key written twice can change class.

## Proof

`Wire.lean` proves that lookup, index, and a write of a JSON value
stay inside the JSON algebra. It does not prove the parser. That
premise stays a premise.

```sh
# The table of places is verification/transfer/untyped.tsv on the
# branch that holds that folder. Pass its path.
ruby verification/research/grok47high-wire-algebra/count.rb path/to/untyped.tsv
ruby verification/research/grok47high-wire-algebra/attack.rb
bin/lean-run --check verification/research/grok47high-wire-algebra/Wire.lean
```

## Narrowing after the wire type

A wire type is wide. A check or a conversion already written on the
line the table names can give a narrower type.

`narrow_count.rb` reads the four pinned trees. Of the 223 wire places,
15 have `to_i`, `to_s`, or `is_a?(String)` on that line. 25 call
`find` with the raw wire value. 183 have neither a check nor a
conversion on that line.

`attack_narrow.rb`: `nil.to_i` and `String#to_i` return Integer.
`Array#to_i` and `Hash#to_i` raise. So `params[:page].to_i` is Integer
only if that param is a String or nil. `to_s` is String even for an
Array, and it does not keep the element's type.

`Check.lean` proves that a successful String check keeps a string, and
that an Integer fails the check.

```sh
ruby verification/research/grok47high-wire-algebra/narrow_count.rb path/to/untyped.tsv verification/targets
ruby verification/research/grok47high-wire-algebra/attack_narrow.rb
bin/lean-run --check verification/research/grok47high-wire-algebra/Check.lean
```

A payload schema could narrow more of the 223. That schema is a
stronger premise, one per payload, and this note does not take it
from tests.

## What this does not settle

223 of 1,645 is a large cluster and not most of the list. Of those
223, only 15 already carry a check or a conversion on the named line.
612 places have cause `rule`, split across 290 distinct reasons. 510
have cause `library`, split across 167 methods; the ten largest
methods cover 245. No single weak premise found here closes most of
the open ways in. A ceiling of that kind is the other result of this
note.
