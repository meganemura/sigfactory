# Forms against parameters that take any value

`run.rb` puts each form in a class of its own in a booted copy of the shop, runs `sigfactory rbs` with `SIGFACTORY_INTERFACES=1`, and reads what it says of the parameter `x`. It then runs the form with a value that answers `name` and with one of a class that answers nothing of its own.
`WRONG` says that the body asked the second value for a method where the type says that any value will do, or came back where the type asks for `name`. For a parameter whose needs hang on the flag `full`, each truth is held to the runs with that truth.

    SIGFACTORY=<checkout> SHOP=<a copy of the shop with its database> ruby run.rb forms.rb /tmp/v2/any
    SHARD=0/7 ... ruby run.rb flags.rb /tmp/v2/flags0      # seven forms, since one with `binding` takes the types from the others
    CHECK=1 ... ruby run.rb callers.rb /tmp/v2/callers      # 41 kinds of values handed on, and what `sigfactory check` prints
    MANY=1 SEED=1 COUNT=60 ... ruby run.rb random.rb /tmp/v2/r1

At commit 162fc18bd544b4d759abd1ba2948806e21979171 with scarp and Ruby 3.4.10:

- Six forms of `forms.rb` are wrong, all of one cause: the value of an assignment that calls a method is what is assigned, whatever the method gives back. `(self.put = x).name`, `y = self[1] = x`, `(self&.put = x)`, and a method that ends with `self.put = x`.
- `flags.rb`, 61 forms: none is wrong.
- `callers.rb`: `check` prints no line on a caller. The form "a value of an interface" prints `WRONG` because the form itself asks the value for its name before it hands it on.
- `random.rb`, seeds 1 to 3 with 60 defs and 4 to 6 with 45: none is wrong. It leaves the assignment out unless `PUT=1`.

At commit 495f5b49ee6ceb98eca5a19c861c2a8bc12ef69b, `forms.rb`, `forms_assign.rb` (22 more ways to write the assignment), and `random.rb` with `PUT=1`, seeds 11 and 12 with 50 defs each, have no wrong form.
