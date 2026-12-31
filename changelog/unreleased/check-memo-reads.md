- Check repeated calls to a memoized method when it can retry after nil
  or false, or return a value computed before the assignment. A successful
  check on the first call need not hold on the second.
