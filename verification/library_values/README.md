# What the library's methods really give

Each file makes one method a call, for `verification/constant_elements/shop_groups.rb`. `verification/constant_elements/miss.rb OUTPUT` prints the rows whose real class the type does not name.

| File | What it asks | Result |
|---|---|---|
| `values.rb` | single calls of Ruby, Active Support, and Rails on plain values | no other cause than the next row |
| `json.rb` | `as_json` of each class | at 1c4ae4306 wrong for Symbol, Range, Regexp, Rational, Complex, and Set |
| `moves.rb` | 8 kinds of time with 99 calls each | none wrong at e0bfadf06 |
