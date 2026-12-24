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

[The goals](../goals.md) ask that the checker reads the application's tests too, and that a type holds for each value. They do not say whether a value that a test puts there for a while counts.

## What the code does now

It takes the safe side. A stub in sight counts as one more definition of its name, so `own` has no type from its body, and neither has `held` (`lib/sigfactory/stubs.rb`).
A stub that can only raise gives no value, and one that calls the method it stands for gives the method's own, so neither counts.

The definition that a stub makes is in the test library, under a name it was handed. A stub whose name no text spells falls under the premise on hidden names, as for a value of a library.

## Size

On three applications of the targets the rule takes the types of 66 of 3,086 places: CodeTriage 16, Campfire 50, Writebook none. Findings stay about the same. Few lines hold most of them: `Time.stub(:now, ...)`, `ResponseCache.instance.expects(:write)`, and `other.expects(:request).returns(:sent)`.

## What would settle it

A sentence in the goals: a type holds for the application's code as it runs outside of a stub. The types that go for this rule would come back.
