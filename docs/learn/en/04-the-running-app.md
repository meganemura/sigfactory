---
title: "How it works · Chat 4: Ask the running app"
---

::: summary In this chat
From here on, we look inside sigfactory. It asks the running app what to write in the manual, the RBS. What it does not know, it says it does not know.
:::

## 1. It is not in the code

**Sora**: I opened the file of `Customer`. It does not mention `name` or `email`.

**Haru**: Rails looks at the database table and adds those methods.

```ruby
# db/schema.rb
create_table "customers" do |t|
  t.string "name", null: false
  t.string "email"
  t.json "preferences"
end
```

**Sora**: So it is not enough to read the code.

**Haru**: Right. sigfactory starts the app once, and asks the app itself.

::: big
Do not guess.
Ask the app
:::

**Sora**: Does it create orders or anything like that?

**Haru**: No. It asks which models, columns, and associations there are, and writes them down.
The tables come from `db/schema.rb`. It asks your database only for what that file does not say.

## 2. From notes to the manual

**Haru**: The answers go into `.sigfactory/facts.json`. Think of it as **a page of facts**.

**Haru**: sigfactory makes the RBS from those facts.

```rbs
def name: () -> ::String
def email: () -> ::String?
```

**Sora**: Only `email` has a `?`.

**Haru**: It means "a string or `nil`".
`name` has `null: false` in the schema, and `email` does not.

**Sora**: That is why it warned me about `email.upcase`.

**Haru**: +👍

**Sora**: But `Customer.new.name` is `nil`, right?

**Haru**: Good question. "`name` is never `nil`" is true for a saved record.

**Haru**: A record that comes straight from `new` gets a different type.
Where sigfactory cannot tell the two apart, it counts the read as "taken as saved", and `sigfactory assumed` lists those reads.

## 3. When it does not know

**Sora**: What about `preferences`, the JSON column? Anything can be in there.

**Haru**: That one gets `untyped`, the word from the last chat.

```json
"preferences": {
  "untyped": "a JSON column has no declared shape"
}
```

**Haru**: It keeps the reason too.

**Sora**: It does not write "probably a Hash".

**Haru**: Never. That is the most important promise of sigfactory.

::: big accent
Exact,
or "I do not know".
Never "close"
:::

**Sora**: Why? "Probably" sounds better than nothing.

**Haru**: When "probably" is wrong, sigfactory tells you that correct code is broken.

**Haru**: What would you do if that happened every day?

**Sora**: I would stop reading the messages.

**Haru**: Exactly. So when it does not know, it says so.

## 4. The shape is known, even when the types are not

**Sora**: What about ordinary classes that are not models?

**Haru**: The running app can say which methods a class has, and how many arguments each one takes.
sigfactory writes that shape, and leaves the types `untyped`.

**Haru**: We call this a **skeleton**. The shape alone finds some mistakes.

```
ShippingQuote.new
→ More positional arguments are required
```

**Sora**: I forgot an argument.

**Haru**: Most of the 573 files that `init` wrote are skeletons like this.

::: summary What Sora learned
- sigfactory starts the app, and asks for its columns, associations, and the shape of its methods.
- The answers stay in `facts.json`, and the RBS is made from them.
- A type is exact, or it is `untyped` with a reason.
:::

**Sora**: What about methods that belong to Rails, like `params`? The app cannot tell you what type they return.

**Haru**: Sharp. That is [the next chat](05-rails-methods.md).
