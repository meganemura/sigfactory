# The type of `json` in a Jbuilder template (rule on paper, not built)

A Jbuilder template writes `json.users @users do |user| … end`.
`json` is a `JbuilderTemplate`, which answers every name through `method_missing`, so sigfactory writes the constant untyped today.
Every call in the template is then untyped, and so is the element that the block takes.

## What would be declared

`JbuilderTemplate < Jbuilder < BasicObject`, with

1. the public methods of the two classes, as the booted app gives them, each untyped in its result,
2. one method for each name that the app's text calls on something other than self, a constant, or a literal, less the names of 1. `method_missing` answers each, so declaring one too many is not wrong,
3. for the names of 2 and for `set!`, `array!`, and `call`, what the block takes.

No method gets a result type. `new` gives a `JbuilderTemplate`.

## What the block takes

`set!(key, value, *args, &block)` yields each element of `value.map` where a value is given, and the builder where none is. `method_missing` hands its arguments to `set!`.

A name gets the typed form

    [T] (_ToAry[T]? value, *untyped) { (T) -> untyped } -> untyped
    () { (JbuilderTemplate) -> untyped } -> untyped
    (*untyped, **untyped) ?{ (*untyped) -> untyped } -> untyped

where `_ToAry[T]` is `def to_ary: () -> Array[T]`: an Array, a relation, and a collection of an association have it. A Hash, a Range, an Enumerator, and a Set do not, so their element is untyped.

It gets the typed form only where every call of that name with a block, in every text, passes no splat, no `...`, and no block argument, and its block takes at most one plain required parameter. Else it gets the last line alone.

## Shapes that decided this form (run on Ruby 3.4.10 and 4.0.6, jbuilder 2.13.0; types with Steep and scarp)

| Shape | At run time | With a first form (`Enumerable[T]`) |
| --- | --- | --- |
| `json.k(hash) { \|k, v\| }` | key, value | both checkers give `k` the pair and `v` nil |
| `json.k(list.each_with_index) { \|x\| }` | the element alone | the pair |
| `json.k(*lists) { \|x\| }` with an empty list | the builder | an element |
| `json.k(nil) { }` | never runs | fine |
| `json.k(Jbuilder.new { … }) { \|x\| }` | a builder | the last line takes it |
| `json.k(Jbuilder::BLANK) { \|x\| }` | the builder | the last line takes it |
| `json.hash`, `json.class`, `json.format` | `method_missing` | right only with `BasicObject` above |
| `json._key 1` (a private method) | `method_missing` | declared as a key |

## What it stands on

- The bodies of `Jbuilder#set!`, `#method_missing`, `#array!`, `#call`, `#_map_collection`, `#_scope`, `#_merge_block`, and of `JbuilderTemplate#set!`, `#array!`, `#initialize`.
- `json` is what the compiled template makes: the handler's text says `json||=JbuilderTemplate.new(self)`, and the facts hold that text. In a partial, `json` can be a local that the render passes, so it stays untyped there.
- The premise on library values, and no text or patch that spells one of these methods for either class.

## To attack

1. A template that is no partial and has `json` as a local: `render "books/show", locals: { json: other }`.
2. A name that a gem or the app defines on `Jbuilder` or `BasicObject` before or after the boot.
3. A collection whose `map` does not give what `to_ary` says: a relation with its own `map` through `extending`, a decorator with `to_ary`.
4. A call that reaches the name without its text: `json.public_send(name, list) { }`, `json.__send__`, `json.method_missing`.
5. A false finding: a call on `json` in a helper under a name that 2 does not hold, such as one in a `.ruby` template.

## Worth

Writebook, everything on: 6 names have `JbuilderTemplate` as their only blocker (`PagesHelper#word_count`, `Leafable#word_count`, `#text_preview`, and the overrides of Page and Section); 13 templates. Campfire has 8 templates, Lobsters and CodeTriage none.
