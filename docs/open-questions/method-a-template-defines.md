# A method that a template defines for its own lines

```erb
<% def row_height = 40 %>
<% rows.each do |row| %>
  <div style="height: <%= row_height %>px"><%= row %></div>
<% end %>
```

## What the code does now

`check` refuses each call of `row_height`, since no signature gives the method to the view.
The page works: Action View runs a template in a method of the view's class, so the `def` gives that class the method.

## Why it is not repaired

`check` could leave the refusal out where the `def` stands above the call, at the top of the template, and takes the arguments, and no type would be written from it.
Three forms of that each hid a call that raises when the page renders:

- All templates give their methods to one class. A partial that renders in between may define the name again with other parameters. No check reads some of these partials, and one in a gem is outside the app.
- The view of a controller stands below that class, so a helper of the same name answers ahead of the `def`.
- A block may run on another object. A list of names such as `each` and `map` does not say so, since a class of the app or of a gem may write a `map` that hands its block to `instance_eval` in another file.

## What would settle it

Leave the refusal out only where all of these hold:

- No other text of the app, no signature, and no template of a gem holds the name.
- No block stands around the call, or the checker says that the block's call reaches a method of Ruby's own, as `Range#each`. A receiver with no type keeps the refusal.

The first point without the templates of gems was tried, and its cases held. The second was not tried.
On the one page of this form that was measured, it would take away 8 of 13 refusals. The other 5 stand in a block on a value with no type.
