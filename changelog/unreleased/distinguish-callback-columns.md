- When two callback blocks share a line, `sigfactory check` uses the closing
  column reported by CRuby for a direct method call to follow the registered
  callback. This keeps checks for a new record on the method it actually calls.
