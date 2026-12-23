# A block with one parameter over an enumerator of pairs

`words.each_with_index.map { |word| word.upcase }` is right in Ruby: the enumerator yields two values, and the block takes the first. The check reads such a block as `|word,|`, and one with `_1`, `it`, or no room for the comma with `each_entry` in place of the call that makes the pairs.

`right_calls.rb` writes right calls alone: 10 sources, the four calls that make pairs, the 16 calls that take the block, and five ways to write the block. In the block and on the result it calls a method that the class of the value has, which Ruby tells it first. Every line a checker reports there is a false finding.

```bash
ruby verification/yielded_values/right_calls.rb FOLDER ^words    # one source at a time, then sigfactory check in FOLDER
ruby verification/yielded_values/right_calls.rb FOLDER --names DIAGNOSTICS
```

Of 2,250 right calls, scarp reports 1,770 without the change and 496 with its first form.

## What the first form brought

**`uniq` and `take_while` give back what the enumerator holds, which is the pairs.** With `each_entry` in their place the result is one of words:

```ruby
words.each_with_index.take_while { _1 != "" }.last.last.succ
words.each_with_index.uniq { it }.map { |word, at| at + word.size }
```

Ruby gives 3 and `[1, 3]`. Without the change both lines pass, and with it Steep and scarp report ``Type `::String` does not have method `last` `` and ``Type `nil` does not have method `+` ``. That is every one of the 120 calls of these two with `_1`, `it`, or `{ |x|x.m }` whose defs get a new line. The form `|word,|` keeps the pairs in the result and brings none.

## Condition

**`each_entry` stands in only where the result holds no element of the enumerator**: not for `uniq` and `take_while`, as already not for `each` after `with_index`. The other 13 give what the block gave, a count, or true and false.

The rest of the lines left are on `main` too: `find_index` may give nil, and the signature of `each` names another value than Ruby gives over an enumerator of an enumerator.

## The next form

`take_while` and `uniq` keep the call that makes the pairs. scarp reports 514 of the 2,250, and none that it did not report without the change.
