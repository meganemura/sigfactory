- Keep checking a chain of method results when an array in another method
  gains a named element type in the same round. A long chain could otherwise
  lose its last results when an unrelated method added a type check.
