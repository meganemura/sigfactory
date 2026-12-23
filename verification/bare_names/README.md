# Names that a library runs with no argument, and names that it joins

## A macro's name

`before_action :told` and `after_commit :told` run `told` with nothing, so the name holds only a method that a call with nothing can run.

1. The claim is on Rails' macro. The word means that only where the class itself is the object of the call: directly in the body of a class or a module, or in an `included` block. In a block of another macro the object may be a library's. In an event of AASM, `after_commit :told` keeps the name, and `told` then gets what the event got (`parcel.ship!("x")`).
2. A def of the macro's name in the app takes the claim away.
3. Conditions under `if:` and `unless:` run with nothing. Other keywords, such as `before_add:`, hand a record on, so their names stay names.

## `render :edit`

The name is data while Rails' own `render` answers. A `def render` of a class that is neither above nor below cannot answer. A delegate, an alias, a class whose superclass the text does not show, and a class made in code can.

## A name that a library joins

A public method may get a value by a name no text holds. RSpec is one such library: `be_heavy("x")` and `be_a_heavy("x")` run `heavy?("x")`, and `have_lid("x")` runs `has_lid?("x")`.

## Files

- `aasm_shop_cases.rb`, `render_shop_cases.rb`: one booted shop per form. Each needs `ONLY` (a name in `FORMS`), and the first also `BASE`, the checkout whose shop is copied.
- `public_shop_cases.rb`: 10 public methods that a library runs with a value, in one booted shop.
