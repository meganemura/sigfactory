# What Jbuilder hands a block

`json.users(users) { |user| ... }` hands the block each user, and `json.book { |book| ... }` hands it the builder. The contract types the blocks of a key, of `set!`, of `array!`, and of a call of the builder (`json.(users) { |user| ... }`). It types no result: `target!` alone gives one that a page uses.

A name that Jbuilder does not define is a key. No signature can list the keys in advance, so sigfactory declares each one that a template or a checked file writes on a builder (`BuilderKeys`).

## Why it is right

- `method_missing` hands the name, the arguments, and the block to `set!`. Version 2.15 makes it an alias of `set!`.
- `set!` with a block yields `self` where the call has no value, through `_merge_block`. With a value it hands the value and the block to the array.
- The array maps the value, and yields each element that `map` gives. nil gives the block nothing.
- `JbuilderTemplate#set!` and `#array!` do another thing only for the options of a partial, and that way runs no block.
- `BuilderBlocks.lean` models these ways, and `builder_blocks_conformance.rb` runs each call on both classes with the installed Jbuilder.

## The forms of the type

A checker takes a pair apart for `|name, price|` only where the block's parameter is written as a pair. So a list has four forms, read in this order:

1. A value with no type, or a list of such values: the block's parameter has no type.
2. A list of pairs, such as a Hash: a pair.
3. A list of other Arrays: no type, since a block with two parameters takes the first two elements.
4. Any other list: its element.

A list that may be nil reaches none of them, and the block's parameter has no type.

## What takes the types away

- Another body of one of these methods in the booted app, or a method in front of one.
- A def of `set!`, `array!`, `_set`, `_array`, or `map` anywhere in the app's texts.
- A text that names `Jbuilder` other than to call a method on it or to open it, as `class Loud < Jbuilder` does: a class below it could answer the keys its own way. What a call or an open class changes, the booted app shows.
- A render that hands a template a `json` of its own, as `locals: { json: other }`.
- For one key, a def of its name on Jbuilder.

## What it assumes

- No library gives Jbuilder a method with the name of a key.
- A render hands a Jbuilder template no `json` but a builder. The template would call the keys on that value and fail.
