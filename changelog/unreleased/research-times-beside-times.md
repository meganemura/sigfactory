- `sigfactory check` says nothing of right code that puts a time beside a time of another class: `Time.now - Time.current`, `Time.now < Time.current`, and the same with a `DateTime`, which Active Support answers and the signatures of Ruby refuse.
  A number beside a length of time, as in `5 < 1.minute`, is one more.
- A column of a date takes a `Time`, one of a datetime takes a `Date`, one of a decimal takes a `Float`, and one of a float takes a `BigDecimal`, in a query and in a write, as Rails casts each.
  `update_columns` leaves a `Date` in a column of a datetime as it is, so there the call is still refused.
