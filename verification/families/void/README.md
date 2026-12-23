# `void` beside an override that has a type

`ruby gen.rb` writes `s/`, one shop for each case of `void_family_cases.rb`, with a row for the method above and one for the override. Run it with `bin/probe`; the stated value `:odd` is no value of the override, so its `HOLE ::Integer` is the right type.
At commit 16e3110bf83a3f472d2c8e278612d1d7462218e1 with scarp, `control dropped` is `void`, and the 18 cases where some code reads the value, through the class, a class below, `super`, an alias, `&:name`, a method object, a send, or an unknown receiver, stay untyped.
