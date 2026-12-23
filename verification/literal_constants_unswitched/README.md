# Constants that hold a literal, with no switch

`LIMIT = 90` is written `::Integer` where no line of the app may write the constant under a name it does not spell. Three kinds of lines are read for what they can do: a send whose names the callers write, a macro that runs a string, and a script that runs without the app. `shop_cases.rb` has the ways through each, and `types.rb` asks the rule alone.

```sh
bundle exec ruby verification/literal_constants_unswitched/types.rb .                      # every form, a second
bundle exec bin/probe --checker scarp verification/literal_constants_unswitched/shop_cases.rb   # ONLY picks a form, NAMES=1 lists them
```

## Conditions

1. **A script runs without the app only where it names no constant of the app.** `bin/rails runner bin/bench` runs it with the app, and nothing in the repository has to say so. A script that reads `NarrowProbe`, or gets it by `const_get`, is meant for that.
2. **A path in a script is compared after it is cleaned, from its end.** `/app/config/environment` and `./config/../config/environment` name the app's file. A `require` with a receiver, or through `Object.send(:require, ...)`, is one too.
3. **A command that a script starts is read in its words.** `-r./config/environment` and `require('./config/environment')` hold a path beside other signs, and a command in backticks is no string node.
4. **A `load` that names a script takes it back.** One reader puts the pieces of `"bin/be" "nch"` together and finds the file. The other compares the pieces, and finds no name.
5. **A method that takes a name is the same method through a send.** `public_send(:to_enum, name)` and `public_send(:alias_method, :other, name)` run what the direct calls run.
