---
title: "RBS Basics 8: The shape of what is inside"
---

::: summary In this chat
"First a string, then an integer." "`:size` is an integer." We look at types that say this about an array and a hash, and at the trap that comes with them.
:::

## 1. Right, and still an error

**Mina**: I wrote a method that returns our best seller: its name, and how many we sold.

::: pin
```ruby
# lib/report.rb
class Report
  def best
    ["Mug", 12]
  end
end

name, count = Report.new.best
puts name.upcase
puts count + 1
```
:::

**Mina**: It is an array with a string and an integer in it, so I wrote this RBS.

```rbs
def best: () -> Array[String | Integer]
```

```
lib/report.rb:9:10: [error]
Type `(::String | ::Integer | nil)`
does not have method `upcase`
```

**Mina**: `count + 1` gets the same kind of error.

**Mina**: But when I run it, it prints `MUG`.

**Haru**: Your type says "an array of some strings or integers". It does not say what is where.

**Mina**: So `name` could be an integer. Or the array could be empty, and `name` could be `nil`.

**Haru**: The type is not wrong, but it is too wide. Let's make it narrower.

## 2. Tuples

**Haru**: Write a type for each place.

```rbs
def best: () -> [String, Integer]
```

**Haru**: This is a **tuple**: an array with a string first, an integer second, and nothing more.

**Mina**: The errors are gone! `Array[...]` says what is inside, and `[..., ...]` says what is where.

**Haru**: If you return them in the wrong order, `[12, "Mug"]`, that is found too.

```
lib/report.rb:3:6: [error]
Cannot allow method body have type
`[::Integer, ::String]` because declared
as type `[::String, ::Integer]`
```

**Haru**: If you put `["Mug", 12]` into a variable first and return the variable, Steep reads it as the wide `Array[String | Integer]`, and reports an error. Return the array directly, and it passes.

## 3. Records

**Haru**: A hash has a type like that too. It is called a **record**. Each key gets its own value type.

```rbs
def spec: () -> { color: String, size: Integer }
```

**Mina**: "`:color` is a string, and `:size` is an integer." You can read it as it is.

**Haru**: Without a record, you write `Hash[type of the keys, type of the values]`.
But with `Hash[Symbol, String | Integer]`, `spec[:size] + 1` is an error, since it could be a string. With the record, it passes.

**Haru**: It finds a key you forgot, too. Return only `{ color: "red" }`:

```
Cannot allow method body have type
`{ :color => ::String }` because declared
as type `{ :color => ::String,
:size => ::Integer }`
```

**Mina**: `:size` is missing! And how do I write a key that may be missing?

**Haru**: Put a `?` in front of it, as for an argument you can leave out.

```rbs
{ size: Integer, ?note: String }
```

**Mina**: Then `spec[:note]` is a `String?`, because it is `nil` when there is no note.

**Haru**: +👍

## 4. The trap

**Haru**: These types are handy, but take care. Let's reverse that array.

```ruby
best = Report.new.best
best.reverse!
puts best[1] + 1
```

**Mina**: After `reverse!` it is `[12, "Mug"]`, so `best[1]` is `"Mug"`. You can't add 1 to that. It crashes!

**Haru**: And what does Steep say?

**Mina**: ...Nothing.

**Haru**: The tuple is the shape at the moment the method returned it. When you reverse it later, Steep still thinks that the second one is an integer.
The same happens when you call `delete(:size)` on a hash whose type says `{ size: Integer }`.

**Mina**: The type turns into a lie.

**Haru**: So use these types for things that you make, return, and then only read. If you want to change what is inside, make a class of your own.

::: unpin
:::

**Mina**: What if I want to return the ticket count and total with names?

**Haru**: Try writing it first. One answer is `def total: (Integer count) -> { count: Integer, yen: Integer }`. If you return just the count, what’s missing?

**Mina**: The `yen` key. Even a free ticket needs it.

::: summary What Mina learned
- A tuple `[String, Integer]` says what is at each place.
- A record `{ size: Integer }` says what each key holds. A key that may be missing has a `?` in front.
- If you change the array or the hash later, the type may no longer fit, and Steep does not notice. Use these types for things you only read.
:::

**Haru**: That was the end of RBS Basics. [The syntax page of RBS](https://github.com/ruby/rbs/blob/master/docs/syntax.md) lists every form there is.

**Mina**: I think I can read it now.

**Mina**: :thanks:

**Haru**: :thanks:
