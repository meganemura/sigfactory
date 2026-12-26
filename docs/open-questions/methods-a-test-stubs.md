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

Nothing: a stub is not read. `own` keeps the type of its body, `String`, and so does `held`, so in that test both types are wrong for a while.

A rule on the safe side was built and measured, and it is not merged: a stub in sight counts as one more definition of its name, but for a stub that can only raise and one that calls the method it stands for.

## Size

On three applications of the targets the rule takes the types of 66 of 3,086 places: CodeTriage 16, Campfire 50, Writebook none. Findings stay about the same. Few lines hold most of them: `Time.stub(:now, ...)`, `ResponseCache.instance.expects(:write)`, and `other.expects(:request).returns(:sent)`.

## What would settle it

A sentence in the goals. If a type holds for the application's code as it runs outside of a stub, the code stays as it is. If it holds in the tests too, the rule is merged and these types go.
