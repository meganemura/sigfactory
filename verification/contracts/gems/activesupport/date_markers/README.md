# Date and time markers

Each reviewed implementation of `acts_like_date?` or `acts_like_time?`
has no parameters and returns the literal `true`. The corresponding Rails
annotations at `ae2b7b9d31db2833648537b149ad41aeefc6089d` say `bool`.
The bodies justify the narrower result. A block may be passed and is
ignored. The result says nothing about a different method named
`acts_like?`, which checks for the presence of a marker.

Date answers the date question, Time and ActiveSupport::TimeWithZone
answer the time question, and DateTime answers both. Each result depends
on its own definition. The contract checks the definition that answers
and closes each name against replacements. The probes include a Date
subclass with a different answer and a module prepended to Time.

The conformance checks each owner, source file, parameter list and value,
passing a block that would raise if called. The Lean model checks that
the observations include the five named results and that no receiver
affects the literal. The unit tests check the shipped types independently.
