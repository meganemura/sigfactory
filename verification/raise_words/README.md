# What leaves `raise` free, and the rules beside it

A def that ends in `raise` gives no value there, as long as no text gives the name to a method and no Thread holds the def's module. Two readings leave a text out: a list of words that ends in a longer text, and a string that is a sentence and no code. These forms get the name, or the code, back out of such a text.

- `pure.rb` asks `Raises` alone, with no project.
- `w_cases.rb`, `g_cases.rb`, and `h_cases.rb` are plain projects for `bin/probe`: a struct or a def on one object, the macros sigfactory knows, and the macros it does not know.
- `shops.rb` writes 26 booted shops, one a form, for `bin/probe --checker scarp s`: what every value gives by a name on a method with no type, a sentence, `Process.spawn` and `Process.exit`, a macro's writer, and a module of an initializer. The probe prints HOLE for each typed form, also for the controls, since each states `:odd`.
- `real.rb` runs a form in a copy of the shop and prints its value.

At commit 042c537af, two forms are written ::String and give another value, and both are untyped at ae938c034: `H1` gives 5, and `sentence_line` gives nil. `process_stub` is typed too, and gives a String while the test's stub stands. `writer_mixed` printed no row.
