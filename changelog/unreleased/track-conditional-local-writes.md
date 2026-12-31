- Keep nil or an earlier literal when a method can skip a string assignment
  such as `@memo ||= (value = "pear")` before reading the local or calling
  a method on it. The same applies to `&&=`.
