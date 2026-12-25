# May a parameter leave out a nil that only an instance variable of a caller may hold?

## What is unsure

```ruby
class ReminderJobTest < ActiveJob::TestCase
  def setup = @customer = Customer.first

  test "it sends one mail" do
    ReminderJob.new.perform(@customer)
  end
end
```

`Customer.first` may give nil, so the type of `@customer` holds one, and so would the type of the parameter of `perform`.
The body then calls every method on a value that may be nil, and the check refuses each of these calls, though no run of the app passes nil.
Without the nil, the type would be one that a caller may break: a nil gets into the body, and into each method that the body hands it on to, before the first call on it raises.

## What the code does now

The parameter stays `untyped`, with the reason in `sigfactory untyped`: the value is an instance variable that may be nil there, and a guard may hold it (`Parameters`).
Every parameter that `perform` hands the value on to stays `untyped` with it.

## Size

Six parameters in the applications measured on December 24, 2026: Campfire 3, Writebook 2, and CodeTriage 1.
Three of the six get the value from a test.
In a trial that gave the one of CodeTriage the class without nil by hand, together with one job that no code calls, 10 more parameters and 3 more results got a type.

## What would settle it

Either of these:

- the guards that keep nil out (`Guarded`) are read during the rounds and not only after them, which settles a value that a guard of the caller holds, but not a test's
- a body that calls a method on the value before anything else can run, in every method it is handed on to, so that no value of a wrong type is ever seen inside
