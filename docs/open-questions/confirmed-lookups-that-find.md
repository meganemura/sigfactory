# May `check` confirm a call on what a lookup gave, when a rule elsewhere says the record is there?

## What is unsure

`find_by`, `where(...).first`, and `gets` give nil where nothing is there, and `check` confirms a call on such a value when nothing around it asks for the nil.
Something far from the line may still make sure that the record is there: a validation of the form, a step of the caller, or a row that the app creates when it is set up.

```ruby
class Invite < ApplicationRecord
  validates :email, inclusion: { in: ->(_) { Customer.pluck(:email) } }

  def greet = Customer.find_by(email: email).greet
end
```

The code above is right as long as nobody deletes the customer in between, and nothing near the call says so.

An `arguments` finding has a gap of the same kind: it stands on the signature of a library, and that signature may be behind the version the app runs.

## What the code does now

`Confirmed#nothing_found?` confirms the first kind.
It does not where the same method asks about the value in any form, hands it to a method that may raise, creates a record of the class, or asks whether there is one.
For an instance variable the whole file must ask nothing.
`Confirmed#too_many?` confirms the second kind.

## Size

Main at 2bdae84f on Writebook, Campfire, CodeTriage, and Lobsters, app code, with types from bodies off: 83 confirmed findings, of which 3 are `nothing_found` and 3 `arguments`.
A person graded all 83 as real.

## What would settle it

One right line of real code that `check` confirms.
Then `nothing_found` needs evidence that reaches past the method, such as every caller, or it goes back to the findings that are not confirmed.
For `arguments`, Reflect could ask the booted app for the parameters of the method, as it does for the names.
