# Does a type have to hold while a test replaces the method with a stub?

## What is unsure

A test can replace a method of the application for a while, and then every body that calls it runs on the stub's value:

```ruby
class CrateReader
  def held = own
  def own = "a"
end

CrateReader.any_instance.stubs(:own).returns(3) # held gives 3 in this test
```

[The goals](../goals.md) ask that a type holds for each value the code gives. They do not say whether a value that a test puts there counts.

## What the code does now

`held` and `own` are `::String`, also where a test in sight spells `:own` in `stub`, `stubs`, or `receive`. This is not the safe side. The definition is in the library that makes the stub, under a name it was handed, so no reading of the application's files counts it. For a value of a library, such as `Rails.env`, the premise on hidden names covers the same form.

## Size

Not measured on the four applications. The forms are in `verification/application_values/stub_cases.rb`.

## What would settle it

- A sentence in the goals: a type holds for the application's code as it runs outside of a stub.
- Or a count of the methods that the tests of the four applications stub, and the types that go when each of these names counts as defined again.
