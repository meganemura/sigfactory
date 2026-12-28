---
title: "The road · Chat 15: Can I trust this label?"
---

::: summary In this chat
A coding agent writes a type for a gift label. We find a call where that promise can break and check the value before we print it.
:::

## 1. What the shop accepts

**Sora**: In our sample shop, a gift message must be text. The string `"42"` is fine, but the integer `42` is a mistake.

**Haru**: Let's add a printer. It gets a message encoded as JSON, a way to send values as text. Ruby reads it back with `JSON.parse`.

**Haru**: Leave out the file name comments when saving the examples to match the line numbers below.

```ruby
# app/models/gift_printer.rb
class GiftPrinter
  def read(text)
    value = JSON.parse(text)
    print_label(value)
  end

  private def print_label(value) = puts(value)
end
```

**Sora**: The input is text. Isn't the result text too?

**Haru**: Try `JSON.parse('42')`. It gives the integer `42`. To get a string, the JSON needs quotes inside it, like `'"42"'`.

**Sora**: In [chat 1 (the missing order)](the-typo.md), I reviewed the agent’s code and missed the case of a customer with no orders. This time I gave the agent our shop rule and asked it to write the types too.

```rbs
# sig/gift_printer.rbs
class GiftPrinter
  def read: (String text) -> void
  private def print_label: (String value) -> void
end
```

**Haru**: Let’s review those types too. sigfactory derived the type of the last order from a Rails association. Here we have a promise the agent wrote.

**Sora**: Does writing `String` guarantee that the printer gets a string?

**Haru**: Let’s check. The printer is private, so start with the call inside the class.

## 2. Find the weak spot

**Haru**: Turn on inference from the code. It is off by default.

```ruby
# config/sigfactory.rb
Sigfactory.infer_types = true
```

**Sora**: I asked about just this file in the shop. Here and below I’ve wrapped excerpts from the warnings.

```
$ bundle exec sigfactory assumed --leaks sig/gift_printer.rbs
sig/gift_printer.rbs:3: possible leak
(rule) for value of GiftPrinter#print_label
(written `String`): the value passed at
app/models/gift_printer.rb:4 is untyped
```

**Haru**: The first address is the promise. The second points to the call that passes the value. The checker has no type for that result. That's a **leak**, a place the promise could break.

## 3. Check before printing

**Sora**: The shop wants to reject numbers. I'll check just before the call.

```ruby
raise TypeError unless String === value
```

**Haru**: With Ruby’s usual `String.===`, that asks whether the value is a string. If it isn't, Ruby stops with an error before printing. If the shop allowed numbers, we'd have to rethink the type instead.

**Sora**: The string `"42"` printed. The number `42` raised `TypeError`. But I ran the same command and still got a warning.

```
sig/gift_printer.rbs:3: possible leak
(argument) for value of GiftPrinter#print_label
(written `String`): a call of `print_label`
that the checker follows to no method
passes `untyped`.
```

**Haru**: Your check stopped the number in this call. The checker couldn't trace the call to a method. Adding the same check again won't tell it which method runs.

**Sora**: What about this one?

```
sig/gift_printer.rbs:2: possible leak
(rule) for text of GiftPrinter#read
(written `String`): no call the checker
read reaches it.
```

**Haru**: That's a separate promise. The checker found no call to `read`. Let's find out who calls it and what they pass in.

**Haru**: For more, try [RBS Basics](rbs-first.md) or [Lean Basics](lean-first.md).
