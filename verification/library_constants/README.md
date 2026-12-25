# Constants of a library that a method reads

- `forms.rb`: 44 small libraries, each read by the reader of bodies in a process of its own and run by Ruby. Run it from a checkout: `bundle exec ruby -Itest -Ilib <path>/forms.rb`, about half a minute.
- `shop_forms.rb`: 62 calls of Active Support and others in the booted shop, and 15 shops in which the app gives a constant or its arithmetic another value, for `verification/constant_elements/shop_groups.rb`.

At 2c3b1e182 the shop forms are right, and `4.megabytes` is an Integer. Seven of the small libraries are wrong:

- a private constant is not listed, so the reader takes one of the same name around it, above it, or at the top (3 forms). For a private class main has this too;
- the library writes the constant again by a string of code, or in a file that a method loads (3 forms);
- the object that the constant holds gets a method of its own later (1 form).

In a booted shop 157 private constants of the gems were found, and 4 have another of their name in reach, all `GeneratedAttributeMethods`.

At 50dd66d91 a private constant is found, however the text of its file hides it: 54 forms, and what is left wrong are the premises that `docs/open-questions/reading-bodies.md` names there, a name written in parts among them.
