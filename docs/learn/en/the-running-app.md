---
title: "How it works · Chat 6: Ask the running app"
---

::: summary In this chat
From here on, we look inside sigfactory. It asks the running app what to write in the manual, the RBS. What it does not know, it says it does not know.
:::

## 1. Where types come from

**Sora**: How does sigfactory know what to write in the RBS?

**Haru**: There are four sources.

| Source | Example | Chat |
| --- | --- | --- |
| The running app | Columns, associations, the names and arguments of methods | This one |
| The code inside the methods of Rails and gems | What `params` returns | [Chat 7 (Rails methods)](rails-methods.md) |
| The code you wrote | What your methods return | [Chat 8 (type inference)](your-own-code.md) |
| A person | What no code says | [Chat 5 (reducing untyped)](unknowns.md) |

**Sora**: So we start with the running app.

## 2. It is not in the code

**Sora**: I opened the file of `Customer`. It does not mention `name` or `email`.

**Haru**: As I said in [chat 4 (setup)](your-app.md), Rails makes those methods after the app starts. It makes them from this table.

```ruby
# db/schema.rb
create_table "customers" do |t|
  t.string "name", null: false
  t.string "email"
  t.json "preferences"
end
```

**Sora**: But then you can read the columns in `db/schema.rb`. Why start the app?

**Haru**: For the columns alone, you are right. But Rails, your gems, and your settings decide which methods come out of them.
And when two methods have the same name, only the running app can say which one is called.

**Haru**: So sigfactory starts the app once, and asks the app itself.

**Sora**: Does it create orders or anything like that?

**Haru**: No. It asks which models, columns, and associations there are, and writes them down.
It reads the tables from `db/schema.rb`. It asks your database only for what that file does not say.

## 3. From facts to the manual

**Haru**: The answers go into `.sigfactory/facts.json`. We call them the **facts**.

**Haru**: sigfactory makes the RBS from those facts.

```rbs
def name: () -> ::String
def email: () -> ::String?
```

**Sora**: Only `email` has a `?`. It may be `nil`.

**Haru**: `name` has `null: false`, so it cannot be empty. `email` does not have that.

**Sora**: That explains `email.upcase` in [chat 1 (the missing order)](the-typo.md). Reviewing just that line wouldn’t tell me whether an email address is required.

**Haru**: +👍

**Sora**: But `Customer.new.name` is `nil`, right?

**Haru**: You noticed. "`name` is never `nil`" is true for a saved record.

**Haru**: What `Customer.new` returns gets a different type. There, `name` is `String?`.

**Haru**: In some places sigfactory cannot tell if a record was saved. There it assumes that it was, and `sigfactory assumed` lists those places.

## 4. When it does not know

**Sora**: What about `preferences`, the JSON column? Anything can be in there.

**Haru**: That one is `untyped`.

```json
"preferences": {
  "untyped": "a JSON column has no declared shape"
}
```

**Haru**: It keeps the reason too.

**Sora**: It does not write "probably a Hash".

**Haru**: No. That is the most important promise of sigfactory.

**Sora**: Why? "Probably" sounds better than nothing.

**Haru**: When "probably" is wrong, sigfactory tells you that correct code is broken.

**Haru**: What would you do if that happened again and again?

**Sora**: I would stop reading the messages.

**Haru**: Exactly. So when it does not know, it says so.

**Sora**: Then a type from sigfactory is never wrong?

**Haru**: :think:

**Haru**: That is the aim. But today there are two exceptions.

1. Assumptions that it does not check, like "this record was saved". `sigfactory assumed` lists those saved-record reads.
2. Holes, where it writes a wrong type. We still find them. When we find one, we fix it, or we stop writing that type.

## 5. The shape alone

**Sora**: What about ordinary classes that are not models?

**Haru**: The running app can say which methods a class has, and how many arguments each one takes.
sigfactory writes that shape, and leaves the types `untyped`.

**Haru**: We call this a **skeleton**. The shape alone finds some mistakes.

```
ShippingQuote.new
→ More positional arguments are required
```

**Sora**: I forgot an argument.

**Haru**: Most of the 640 files that `init` wrote are skeletons like this.

::: summary What Sora learned
- sigfactory starts the app, and asks for its columns, its associations, and the shape of its methods.
- The answers stay in `facts.json`, and the RBS is made from them.
- The aim is that a type is exact, or `untyped` with a reason.
:::

**Sora**: What about methods that belong to Rails, like `params`? The app cannot tell you what type they return.

**Haru**: Good question. That is [the next chat](rails-methods.md).
