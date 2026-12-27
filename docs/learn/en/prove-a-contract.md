---
title: "More Lean · Extra 1: Prove one contract"
---

::: summary In this chat
The contract in [chat 12 (what is proved)](what-is-proved.md) had a proof of one line. This one needs a proof by cases. We follow it from the code of Rails to the type in your app. Read [chat 10 (tests and proofs)](test-and-proof.md), [chat 11 (reading Lean theorems)](reading-lean.md) and [chat 12 (what is proved)](what-is-proved.md) first.
:::

## 1. The wrong argument

**Sora**: My basket has a `place` method that creates an `Order`. I meant to pass in the customer placing the order, a `Customer`, but I handed it a `Coupon` instead.

::: pin
```ruby
class Basket
  def place(customer)
    Order.create!(customer: customer)
  end
end
```
:::

```
ActiveRecord::
  AssociationTypeMismatch:
Customer(#…) expected,
got #<Coupon …>
which is an instance of
Coupon(#…)
```

**Sora**: "I want a `Customer`, and I got a `Coupon`." Rails stopped me. (I left out the object IDs and the details of the coupon.)

**Haru**: `Order` says `belongs_to :customer`. The method that sets that `customer` checks the class.

**Sora**: Then we should know the type of the argument of `place` without running it.

**Haru**: Let's put what we want to say in one sentence.

**Haru**: "If `create!` came back without an exception, the value was a `Customer`, `nil`, or `false`."
That is what we prove in Lean.

**Sora**: `nil` and `false` too?

::: unpin
:::

## 2. Build the model

**Haru**: Look at the real code. This is the part of Active Record that matters.

::: pin
```ruby
# The code inside Rails (a part of it)
def replace(record)
  if record
    raise_on_type_mismatch!(record)
```
```lean
inductive Value where
  | empty   -- nil
  | no      -- false
  | object (ofClass : Bool)
      -- of the class?

def replace : Value → Option Value
  | .object false => none
  | value => some value
```
:::

**Sora**: It says `if record`, so it never checks the class of `nil` or `false`. That is why they pass.

**Haru**: +👍

**Haru**: The second block is the model. `inductive` means "one of these forms". A `Value` has three forms.

**Sora**: There are many more values than that. Strings, numbers...

**Haru**: They are all an `object`. This method cares about one thing: is it a `Customer`? So that is all the model keeps, as `ofClass`.

**Sora**: And `Option Value`?

**Haru**: "A value, or nothing." It is a little like `Value?` in RBS. Here, `none` stands for "it raised".

**Sora**: "An `object` of another class raises. Anything else is stored." I can read it.

::: unpin
:::

## 3. Prove it by cases

**Haru**: As a type, that sentence is `(Customer | false)?`. The model also has to say which values that type holds.

::: pin
```lean
def Value.taken : Value → Bool
  | .empty => true
  | .no => true
  | .object ofClass => ofClass

theorem written_is_taken
    (value : Value)
    (back : (replace value).isSome
      = true) :
    value.taken = true := by
  cases value with
  | empty => rfl
  | no => rfl
  | object ofClass =>
    cases ofClass <;>
      simp_all
        [Value.taken, replace]
```
| You see | You read |
| --- | --- |
| `(value : Value)` | For any value |
| `(replace value).isSome` | It came back without an exception |
| `value.taken` | The type holds it |
:::

**Sora**: "For any value: if it came back without an exception, the type holds it."

**Haru**: In the proof, `cases` means "take each form on its own". For `empty` and `no`, you only have to look (`rfl`).

**Haru**: For the third form, we split again: `ofClass` is `true`, or it is `false`. `simp_all` says "open the definitions, compute, and finish it".

**Sora**: What if `Value` had a fourth form?

**Haru**: Lean says "there is no proof for that case" and refuses. You cannot forget one.

::: big accent
No case
gets lost
:::

**Sora**: But what if we forgot to put the fourth form into the model?

**Haru**: Good question. Lean cannot know that. It is the bad copy from [chat 12 (what is proved)](what-is-proved.md). So in part 5 we compare the model with the real thing.

::: unpin
:::

## 4. Any number of them

**Haru**: `create!` takes as many names as you like, as in `create!(customer: a, note: b)`.

**Sora**: "It holds for one, it holds for two..." That never ends.

**Haru**: So we write it for a list. `assign` is a model that sets them one after the other. If one raises, the result is `false`.

::: pin
```lean
theorem assigned_is_taken
    (attributes : List Attribute)
    (value : Value)
    (back :
      assign attributes = true)
    (given : .belongsTo value
      ∈ attributes) :
    value.taken = true := by
  induction attributes with
  | nil => cases given
  | cons first rest ih =>
    simp only [assign,
      Bool.and_eq_true] at back
    cases given with
    | head =>
      exact written_is_taken
        value back.1
    | tail _ later =>
      exact ih back.2 later
```
:::

**Sora**: I read only the claim. "For any list of attributes: if it came back, and the value of a `belongs_to` is in the list, then the type holds that value."

**Haru**: Perfect. The proof is by **induction**. Think of dominoes.

1. It holds for the empty list.
2. If it holds for a list, it also holds for a list with one more.

**Sora**: With those two, all of them fall, however many there are.

**Haru**: `ih` is the part that says "the shorter list is already done". It is short for induction hypothesis.

::: unpin
:::

## 5. Compare with the real thing

**Haru**: So far we spoke about the model. Now we hand values to the real Active Record.

**Haru**: There are seven ways to call it, such as `create!` and `update`. Each one gets eight kinds of value, on test tables in memory.

| The value | Did it come back? |
| --- | --- |
| A record of the class | Yes |
| A record of a class below it | Yes |
| `nil` | Yes |
| A record of another class | No |
| `true`, an ID, a hash, a wrapped record | No |

**Sora**: `false` is not there.

**Haru**: Well spotted. We do not try `false`. Rails lets it through today, and a newer Rails raises another exception for it.
The theorem counts `false` among the values that may come back. So what it says holds in both.

**Haru**: What we saw becomes a Lean file, called a **certificate**. This is a short one.

::: pin
```lean
theorem what_we_saw : agrees [
  (.object true, true),  -- a Customer
  (.empty, true),        -- nil
  (.object false, false)] -- a Coupon
    = true := by decide +kernel
```
:::

**Sora**: Does `agrees` mean "everything we saw is what `replace` answers"?

**Haru**: Yes. Now change it to say that a record of another class came back. Lean refuses. The message is long, so this is only its frame.

```
error: Tactic `decide` proved that
the proposition
  agrees … = true
is false
```

**Sora**: "I proved that you are wrong." Not shy, is it?

**Haru**: But a certificate only says that the calls we tried match the model. It says nothing about values that we did not try.

**Sora**: So that part is like a test.

::: unpin
:::

## 6. It becomes a type

**Haru**: Last, your app. Turn on `infer_types`, the switch from [chat 8 (type inference)](your-own-code.md). Then the argument of `place` gets this type.

```rbs
def place:
    (::Customer? customer) -> …
```

**Sora**: Where did `false` go?

**Haru**: The theorem gives `(Customer | false)?`. But in the RBS that sigfactory writes, `create!` does not take `false`. `place` only passes the value on, so its type follows that.

```
app/services/till.rb:4:21: [error]
Cannot pass `Coupon` as `customer`:
`Basket#place` needs a value
of class `Customer`
```

**Sora**: It found my `Coupon` before I ran anything!

**Haru**: :wow:

**Sora**: So what makes this type right? Let me list it.

| Part | How we check it |
| --- | --- |
| If it returned, the type was right | A proof in Lean |
| The model matches Rails | Read the code, run the real one, and compare |
| The Rails in my app has the same code | Compare fingerprints in the running app |
| My app has no `customer=` or `create!` of its own | Ruby code that looks at the running app and its code, checked by tests |
| `place` always hands the value to `create!` | Ruby code of sigfactory, checked by tests |
| No object lies when asked `is_a?` | A premise. We take it for granted |

**Haru**: +👏

**Haru**: The proof is one link of a chain. It is the strongest link, but it does not reach the type alone.

**Haru**: The real one is [AssociationWriters.lean](https://github.com/meganemura/sigfactory/blob/main/verification/contracts/gems/activerecord/association_writers/AssociationWriters.lean). The Lean code in these extra chats is a smaller copy, and you can [run it in your browser](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean).

::: summary What Sora learned
- A model keeps only what the method cares about.
- `cases` splits a proof into cases, and `induction` is the row of dominoes for "any number". Lean notices when a case is missing.
- To see if the model matches the real thing, we run the real thing. The result becomes a certificate, and Lean holds it against the model.
:::

**Sora**: That is one contract. What if there are many, and they rely on each other?

**Haru**: In [the next chat](take-types-back.md), we prove the two promises of [chat 11 (reading Lean theorems)](reading-lean.md) to the end.
