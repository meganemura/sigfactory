- `sigfactory templates` and `sigfactory checked` list, under `apart` in `templates.json`, the calls that reach none of the app's controllers though their receiver has no type.
  A rename tool can then rename an action such as `update` without asking for a type at each `record.update`.
  The list takes for granted that no gem hands a controller on, and says so.
