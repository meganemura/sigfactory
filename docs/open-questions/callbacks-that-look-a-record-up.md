# Callbacks that look a record up and guard it

Many controllers find a record in a callback of more than one statement, or with a `return` in the value:

```ruby
def set_order
  @order = Order.find_by(id: params[:id])
  redirect_to root_path unless @order
end

def pick_order
  @order = Order.find_by(id: params[:id]) || return
end
```

## What the code does now

`Guarded` takes the class of the variable from a callback whose body is one write, whatever its value calls.

- The first callback has two statements, so its class is not taken. Where another action writes `@order = Order.new`, `@order.created_at.iso8601` behind the callback is refused for the nil of a new record that never gets there.
- The second gives `Order` alone. A `return` stops no request, so the action runs with nil. `sigfactory check` misses that nil, and with types from bodies the parameter of a private method that the action hands `@order` to is written `::Order`, which is too narrow.

## Why it is not repaired

Reading longer callbacks, and giving the class up behind a `return`, refused right code each time:

- `|| (return not_found)`, where a method of the app has rendered.
- `|| return` with `return head(:not_found) unless @order` in the action, or with a second callback that asks.
- The same, where the action hands `@order` to a private method or to an object that keeps it.

## What would settle it

One rule for the check and for the types: keep the class of the write, add nil where a `return` may leave ahead of it, and take that nil away where the guards show it is gone.
The class goes only where an earlier callback of the action writes the variable too.
Not measured: how many controllers have either form.
