# Does a guard end at `save` where a callback of the record may write the variable?

## What is unsure

`save` runs the callbacks of the record, and one of them may take away a value that a line above has tested:

```ruby
class Order < ApplicationRecord
  after_save :forget

  def forget = @buyer = nil

  def ship
    return unless @buyer

    save!
    @buyer.name # NoMethodError
  end
end
```

A check that ends the guard at such a call finds this error.
Each form of that check also refused code that is right, since the text of the callback does not say what holds once `save` came back:

```ruby
# No after callback ran where the store failed.
if save then "sent" else "not sent to #{@buyer.name}" end

# Another callback, or the rest of this one, gives a value again.
before_save :forget
after_save :renew
def renew = self.buyer = Customer.first!

# The callback asks the variable itself.
def tidy = (@label = nil if @label.blank?)

# The callback does not run for a record that is stored already.
after_create :forget
return unless @buyer && persisted?
save!
@buyer.name
```

An earlier form also took other calls for a store of the record, as `list << @buyer.name`, and callbacks of an event that the call does not run, as `after_initialize` with `save`.

## What the code does now

`Guarded` (`lib/sigfactory/guarded.rb`) keeps the guard at a call that a library answers on self, so `sigfactory check` says nothing of `@buyer.name` in `ship`.
This holds for the check alone: a type stands on what `OutsideWrites` says, which counts such a call.

## Size

Not measured.
Counting the models of the target applications whose callback writes nil to an instance variable would measure it.

## What would settle it

A rule that ends the guard only where nil surely stands after the call: the store gave true, the callback runs for each such store, it writes nil with no question about the variable, and no other callback of the call writes it.
Real code with such an error would say whether the rule is worth its size.
