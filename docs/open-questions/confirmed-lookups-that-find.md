# May `check` confirm a call on what a lookup gave, when a rule elsewhere says the record is there?

## What is unsure

`find_by` and `where(...).first` give nil where nothing is there, and `check` confirms a call on such a value when nothing around it asks for the nil.
Something far from the line may still make sure that the record is there: a check in another class ahead of the call, a validation, or a row that the app creates when it is set up.

```ruby
class Greeter
  def greet(email) = Customer.find_by(email: email).name
end

class Desk
  def welcome(email)
    return unless Customer.exists?(email: email)

    Greeter.new.greet(email)
  end
end
```

This code is right as long as nobody deletes the customer in between, and nothing in the file of the call says so.

## What the code does now

`Confirmed#nothing_found?` confirms the finding in `greet`.
It does so only where the value is read for the first time, no condition or block stands around it, everything ahead of it in the method is on a short list of calls that do nothing, and the file neither names the class nor calls the method anywhere else.
It leaves the lookups of controllers, mailers, jobs, and channels alone, since a callback of a class above may have checked.

## Size

Writebook, Campfire, CodeTriage, and Lobsters, app code, on a main of 2026-12-30, with types from bodies off: 76 confirmed findings.
One of them is a `nothing_found`, on `gets`, and none is on a lookup of a record.
All 76 were graded as real by reading the code.

## What would settle it

One right line of real code that `check` confirms.
Then the evidence needs every caller of the method, or a lookup goes back to the findings that are not confirmed.
