# A local after `note ||= raise("none")`

The checkers give a local the type of the value that `||=` writes and leave the old value out, so after such a line it is `bot` and each call on it is refused. The fix (0fde7e94c) has the checker read the file again with `or ` in place of `||=`, and takes what it says then.

`twins.rb` compares the check of a file with `||=` with the check of the same file where a person wrote `or`. 50 bodies on a booted shop: guards, loops, rescues, blocks, a nil that is left, misspelled names, and the reads that make the check read a file once more.

```bash
SIGFACTORY=<checkout> CHECKER=scarp ruby verification/or_raise/twins.rb APP   # APP: a copy of the fixture shop with its database, 40 s
```

| | refusals with `\|\|=` | with `or` |
| --- | --- | --- |
| before the fix (9cd6cd103) | 59 | 33 |
| 0fde7e94c, scarp | 33 | 33 |
| 0fde7e94c, Steep | 32 | 33 |

The equal sums hide four lines (three with Steep), all of one cause: **the passes after it read the text as it was, with `||=`.** `ReaderTests` and `RangedRand` have the checker read the file once more and drop a refusal of a nil that is gone there. In that text the local is `bot`, so the refusal is gone for the wrong reason.

- **Two true findings are lost.** In a def with a test such as `if coupon&.percent`, `code ||= raise("none")` and then `code[0].upcase`: `code[0]` is nil for an empty text, and nobody says so. Before the fix the line was refused for `bot`.
- Two false ones stay: `rand(1..6) + 1` beside such a line, and an element of `Array(value)` (scarp).

Condition: the text with `or` stays in place for every pass that follows, as the text that `RangedRand` and `ReaderTests` write into, and the one that `WrappedLists` reads. Lines and columns are the same, so nothing else moves.
