- Keep nil or a previous literal when a method starts with a conditional
  assignment such as `@memo ||= (value = ...)` and then reads the local.
  The same applies to `&&=`.
