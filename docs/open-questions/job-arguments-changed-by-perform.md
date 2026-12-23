# Does a list that a job's `perform` changes, and that a retry hands it again, keep the type of its elements?

## What is unsure

```ruby
class PackJob < ApplicationJob
  retry_on Timeout::Error

  def perform(sizes)
    sizes << "large"
    deliver(sizes)
  end
end

PackJob.perform_later([1, 2])
```

The first run gets `[1, 2]`. When `deliver` raises, Active Job puts the job back in the queue with the same list, so the second run gets `[1, 2, "large"]`.
The type from the calls is `Array[Integer]`. The checker refuses `sizes << "large"` against that type, and the value of the second run is one that the type does not hold.
Any method that changes a list it is given has the same gap: its caller holds the list after the call.

## What the code does now

`perform` gets `Array[Integer]`, as another method's parameter does, and `sigfactory check` reports the line that adds the string. `Performed` does nothing of its own about it.

## Size

Not measured.

## What would settle it

- One rule for a list that a parameter holds and a body changes, whoever calls the body. The rule for lists that change decides it for locals and variables today.
- A count of the parameters with a list type whose body changes the list.
