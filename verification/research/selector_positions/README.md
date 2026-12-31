# Can a checker attach a method owner to just one call?

On one line, `["x".unpack1("m"), 1.unpack1("m")]` has a String call
and a missing method. Pooling owner lists by line and name can lend the
first call's evidence to the second when the latter contributes an empty
list. Even the expression's start column repeats in `x.strip.strip`.

Run `ruby check.rb` and `ruby count.rb GEMS_DIRECTORY` from here with
Steep installed. The directory holds gem directories. The scan reads
`*/lib/**/*.rb` as UTF-8. The digest covers sorted relative paths followed
by a zero byte and the binary SHA256 of each file. Missing counters are zero.

Ruby 3.4.10, Prism 1.9.0 and Steep 2.1.0 parsed 4,769 files with digest
`9648d12954b880e605e81e66ff0b9792db3a8e6195201c6e6881bb8b424bd154`.
For each Prism CallNode whose message spells its ASCII identifier (including
an optional final ? or !), count occurrences beyond the first per file
and method name, varying the remaining key.

| Position | Extra occurrences across 368,654 calls |
| --- | ---: |
| Expression start line | 14,515 |
| Expression start line and character column | 2,112 |
| Message start line and character column | 0 |

At 3,638 calls the message byte column differed from the character column.
Use the same coordinate convention on both sides. Lines start at one and
columns at zero. The counts measure duplicate keys, not missed diagnostics.

Steep's parser here translates Prism into Parser nodes. It provides a
comparison of representations, not an independent Ruby parser. We compare
the selector positions of send and csend before type checking. In
`self.value ||= 1` the translation has a send for the reader while the
Prism visitor sees a compound assignment outside CallNode.

All 368,654 Prism keys occurred among the 368,814 translated keys. The
translation had 160 additional keys across 86 files and no duplicate
keys. The assignment example explains one way the sets can differ.

For the same unchanged text, match a unique selector on each side and
skip absent or ambiguous evidence. Never borrow a neighbor's owner.
This leaves singleton overrides, transformed source maps, operators,
and the checker's actual choice of owners to separate checks. Repeat
the measurement before relying on it with other parser versions.
