# Made texts

What the methods of Active Support that make a text or a list give: `title.squish`, `name.parameterize`, `tags.compact_blank`.

## What it writes

| Methods | Type |
| --- | --- |
| `String#remove!` | `(*untyped patterns) ?{ (untyped) -> untyped } -> self` |
| `String#remove` | `(*untyped) -> ::String` |
| `String#squish`, `demodulize`, `underscore` | `() -> ::String` |
| `String#humanize` | `(?capitalize: untyped, ?keep_id_suffix: untyped) ?{ (untyped) -> untyped } -> ::String` |
| `String#pluralize` | `(?untyped count, ?untyped locale) ?{ (untyped) -> untyped } -> ::String` |
| `String#singularize` | `(?untyped) -> ::String` |
| `String#parameterize` | `(?separator: untyped, ?preserve_case: untyped, ?locale: untyped) -> ::String` |
| `String#truncate` | `(untyped) -> ::String`, and `untyped` with options |
| `Array#to_sentence` | `(?untyped) -> ::String` |
| `Array#compact_blank` | `() -> ::Array[untyped]` |
| `Hash#compact_blank` | `() -> ::Hash[K, untyped]` |
| `ActiveSupport::MessageVerifier#generate` | `(untyped, **untyped) -> ::String` |
| `ActiveSupport::Digest.hexdigest` | `(untyped) -> ::String` |
| `ActiveSupport::JSON.encode` | `(untyped, ?untyped) -> ::String` |

The parameters keep the shape of the skeleton, so no call that runs is refused.

## Why each body gives that

- `humanize` delegates both keywords to the Inflector. It duplicates the
  converted text and returns that local variable after the substitutions
  (`humanize_is_text`). Neither the rules nor the optional capitalization
  supply the return. The wrapper and the module dispatch must both match.
  Rails at `ae2b7b9` annotates the wrapper in
  `activesupport/lib/active_support/core_ext/string/inflections.rb`.
- `remove!` discards every substitution result and ends with the original
  receiver (`removeBang_identity`). The check compares object identity even
  with no patterns and on SafeBuffer. The block is never yielded to.
  Rails at `ae2b7b9` annotates the same body as returning `self` in
  `activesupport/lib/active_support/core_ext/string/filters.rb`.
- `remove` and `squish` copy the receiver, change the copy in place, and end with `self`.
- Rails inline source `ae2b7b9d31db2833648537b149ad41aeefc6089d` in
  `activesupport/lib/active_support/core_ext/string/inflections.rb` suggests
  a String result for `pluralize`. A count equal to one copies the receiver.
  Other counts delegate to the Inflector. Keep both optional inputs open,
  since even a float equal to one takes the copy branch. Preserve the
  optional block of the skeleton. Ruby accepts it without yielding.
- The Inflector takes `to_s` of the word, and ends with it, with a part of it, or with a copy that `sub!` and `gsub!` changed. A rule changes the text and never the class.
- `parameterize` changes what `transliterate` gives. That is a copy of an ASCII text, or what I18n's table gives for another: `string.gsub`.
- `to_sentence` ends each way in a new String. The locale's words and the options stand between the parts.
- `compact_blank` is Ruby's own `reject`, which keeps some elements and adds none. A nil among them is gone, which RBS cannot say, so the elements are untyped: with the type of the list's own, a checker refuses right code such as `[name, nil].compact_blank.map(&:upcase)`.
- `generate` encodes what the serializer gives with Base64, and adds to that String.
- `hexdigest` is a part of what a digest class gives. `encode` is what the json gem writes, changed in place.

Each of Ruby's own methods in these bodies is a `core:` method: the booted app says who answers it.
`core:` holds the ones whose value the result is, and not the ones that change a String in place, such as `gsub!`, since the bodies do not read what those give.

## Where it stays untyped

- A class below String, Array, or Hash has a `dup`, a `to_s`, or a `reject` of its own. `ActiveSupport::SafeBuffer` is asked in the booted app. The `reject` of the hash with indifferent access, `ActiveSupport::OrderedHash`, `Rack::Headers`, `Hashie::Mash`, and `Sinatra::IndifferentHash` is read, and so is the `encode` of `GlobalID::Verifier`; an app that lacks one of these gems keeps the types.
- A class of the app answers one of these names itself, at the boot or in a text that runs later.
- A def on the Inflector, on I18n, or on Base64 itself (`def I18n.transliterate`) answers ahead of the def of the module that the contract read. The booted app says who answers on each of these objects, and the texts of the app are read for a definition that runs later.
- For `parameterize`: a locale's transliteration rule is a Proc, which may give any value, I18n has another backend or another handler of its own errors, whose answer is the result, or it does not refuse a locale that no list names, whose rule nobody read.
- For `hexdigest` and `encode`: another digest class or encoder is set, as Oj sets one.

## What is left out

**`truncate` with options.** `options[:omission]` may be any object with a length, and a cut shorter than it gives its copy. That overload stands first, since a checker takes `**options` for no argument where the overload has no place for it.

**`compact_blank` on Enumerable.** `list.lazy.compact_blank` is a lazy list. The type is written on Array alone.

**`index_by`.** RBS says that `each_with_index` hands a block one pair, and Ruby hands `index_by` the first of two values.

**`inquiry`.** Its String answers any name that ends with `?`, so its class would refuse calls that run.

**`blank?`, `present?`, `presence`, `in?`, and `megabytes`.** These methods remain outside this contract.
