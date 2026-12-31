- Keep the previous value of a local, or nil, when a method directly uses a standalone
  `@memo ||= (value = ...)` or `@memo &&= (value = ...)` skips the assignment.
