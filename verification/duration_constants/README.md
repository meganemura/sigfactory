# Durations, and constants whose name a library also holds

`values.rb` prints the class of each expression with a duration, in the bundle of an app (run on Active Support 8.1.4.1). `lookups.rb` needs Ruby alone and prints which of two constants of one name a read finds.

- A number or a date on the left gives another class than Ruby's own signature says: `60 * 5.minutes` is a Duration, and `Date.today + 1.hour` a TimeWithZone, where `Date.today + 1.day` is a Date. A refusal that is dropped must leave the value untyped.
- A `def` of a library's class inside a module of the app reads the library's constant first, though the module has one of the same name. The booted app does not hold that nesting: only the text shows it.
- A module of the app that is mixed into a library's class later, or in a file the boot does not load, puts both in one lookup.
