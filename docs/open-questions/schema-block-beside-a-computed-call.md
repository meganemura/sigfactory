# The block of a schema file beside a computed call

```ruby
class Notifier
  def tell(on, name, *args) = on.send(name, self, *args)
end

ActiveRecord::Schema[8.1].define(version: 1) do
  create_table "bins" do |t|
    t.string "code"
  end
end
```

## What the code does now

With `Notifier` in the app, `check` refuses `create_table` with "Type `::Object` does not have method `create_table`".
The call by a computed name may give `define` another body, so the contract that says who runs the block does not stand, and the checker reads the block on the self around it.
Without such a call the contract stands and nothing is refused.

## Why it is not repaired

Active Record runs the block on a migration, so `check` could read it there and write no type from it.
Three forms of that each lost something:

- A note on the block, merged by path, took away the notes other rules had put in the same file.
- A note on the block replaced a type the app's own signature gives `define`, and refused right code.
- A second reading that only takes refusals away also took `create_table "bins", { id: false }` away. Ruby raises an ArgumentError there, and the second reading refuses it with other words.

## What would settle it

Read the file a second time on the migration, and take a refusal on `Object` away only where the second reading brings no new line inside the same call, from its first line to its last.
That rule was not tried.
