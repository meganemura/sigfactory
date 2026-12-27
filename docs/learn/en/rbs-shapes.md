---
title: "RBS Basics 3: What if a name is missing?"
---

::: summary In this chat
What if a guest gives no name? Read the types of an array and a block too.
:::

## 1. Can I leave the name out?

**Mina**: I’m printing name tags at the door. What if someone leaves the name blank?

**Haru**: Pass Ruby’s `nil` for no name. Write `String?` to accept a string or `nil`.

```ruby
class Badge
  def label(name)
    return "Guest" if name.nil?
    name.upcase
  end
end
```

**Mina**: We return early for `nil`, so only strings reach the last line.

**Haru**: Right. Which of these two signatures fits that method?

```rbs
def label: (String?) -> String
def label: (?String) -> String
```

**Mina**: I can call `label(nil)`, but `label()` needs an argument. The first one?

**Haru**: Yes. A leading `?` marks an optional argument. For the second signature, give Ruby a default too, as in `def label(name = "Guest")`.

## 2. A list of names

**Mina**: Can I pass everyone together, like `["Kai", nil]`?

**Haru**: Put the element type inside square brackets. `String?` is short for `String | nil`. The bar means either one. That’s a union type.

```rbs
def labels: (Array[String?]) -> Array[String]
```

**Mina**: The input may include `nil`, but every result is a string.

**Haru**: Right. What if the caller wants to supply the printing step for each label?

```ruby
def print_each(names)
  names.each { |n| yield label(n) }
end
```

```rbs
def print_each: (Array[String?]) { (String) -> void } -> void
```

**Mina**: There’s another arrow inside the braces!

**Haru**: That’s the block type. Each `yield` passes one string. The inner `void` says we ignore the block’s result. The outer one asks callers to ignore the result of `print_each`.

## 3. Try writing a signature

**Mina**: I want a seat number on each badge. Some people don’t have one yet.

**Haru**: Use a keyword argument called `seat:`. That means you pass it by name. Write a signature for this Ruby code before you read the answer.

```ruby
class Badge
  def tag(name, seat: nil)
    text = name || "Guest"
    seat ? "#{text} (#{seat})" : text
  end
end

Badge.new.tag("Kai", seat: 7)
```

**Mina**: Leaving out `seat:` gives me the default `nil`. I can also pass `seat: nil`. Do I need two question marks?

```rbs
class Badge
  def tag: (String? name, ?seat: Integer?) -> String
end
```

**Haru**: Exactly. The first `?` lets you omit the keyword. The second allows a `nil` value. What if there’s no name and no seat?

**Mina**: `Badge.new.tag(nil)` gives me `"Guest"`. Still a string!

::: summary What Mina learned
- A missing value can be `nil`. Leaving an argument out is a separate choice.
:::

**Haru**: Up next — [What is bot short for?](bot-and-top.md)
