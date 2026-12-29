# Pages after an early return

Rails renders the page of an action that returns with nothing rendered.
What the action writes after that `return` never reaches the page:

```ruby
def edit
  @order = Order.new
  return if params[:blank]

  @order = Order.find(params[:id])
end
```

`edit.html.erb` then reads a new record, whose `created_at` is nil.

## What the code does now

`Guarded::Walk#page_type` gives the page the type of the action's last write, whatever returns in front of it.
So `sigfactory check` misses `@order.created_at.iso8601` in that page.
No written type stands on this.

## Why it is not repaired

Taking the class away behind a `return` refused right code, in forms that ordinary controllers have:

- `return not_found if params[:blank]`, where `not_found` is a method of the controller that renders.
- `return unless stale?(@order)`, or `return unless staff!`, where a library or another method has answered.
- A callback that loads the same record first, with `find_by` and a guard, or with a write in each branch of an `if`.

In each of them the page never sees a new record or a nil.

## What would settle it

- Read what a method on self has rendered, for the methods of the app and for the ones of Rails that answer.
- Compare the classes that every write ahead of the `return` may leave, in the action and in the callbacks that run for it, and count their nil apart.
- A count of how often an action builds a record, returns with nothing rendered, and only then loads one. No case has come from an app so far.
