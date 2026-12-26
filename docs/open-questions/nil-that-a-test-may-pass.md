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

The parameter takes the class without the nil where no code sees that nil (`NilStops`): each read of it is the receiver of a call that raises on nil, or stands behind such a call, in the method and in every method of the object that it hands the value to.
A run with nil then ends in a `NoMethodError`, and no line reads the parameter as the class while it holds nil.
That goes only for a call in a test that the app's Steepfile does not name, and `sigfactory check` says nothing of the nil that such a test may pass.
A nil that code of `app/` may pass keeps the parameter `untyped`, since the check would refuse that call where a guard such as `return unless ready?` holds the nil back.

Every other parameter of the kind stays `untyped`, with the reason in `sigfactory untyped`: the value is an instance variable that may be nil there, and a guard that sigfactory does not see may hold it (`Parameters`).
Every parameter that the method hands the value on to stays `untyped` with it.
That is so where the body asks `if customer` or `customer&.name`, keeps the value in a variable, or passes it to another object or a library before it calls anything on it.

## What would settle the rest

The guards that keep nil out (`Guarded`) are read during the rounds and not only after them.
That is done: it settles a value that a guard of the caller holds, but not a test's.
