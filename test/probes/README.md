# Known counterexamples

Each file here sets `CASES`, a list of soundness probes in the form `bin/probe` reads: `[name, source, expression]`, `[name, source, expression, target]`, or `[name, source, expression, owner, method]`.
The source is a small plain project, the expression runs after it is loaded, and the type sigfactory writes for the target must hold the value the expression returns.
The head of `bin/probe` has the full form.

CI's probes job runs every case on the change and on its base, and fails only where a HOLE or an error is new.
A case that main still fails stays here: it records a hole that is known, and a change that closes it shows as gone in the job's output.

A new counterexample is a new case, in an existing file of its kind or in a new `*cases*.rb` file under a folder named after the kind.
Write invented code only, in English.
Run it before you hand it on:

```bash
bundle exec bin/probe --base main test/probes/KIND/cases.rb
```

Some counterexamples need a booted Rails app, such as an association that extends its relation or an RSpec `let` that a nested group replaces.
Their file sets `SHOP` as well: the files to write into a copy of the fixture shop, the text to insert before an anchor in a file, and lines for `config/sigfactory.rb`.
Each case of such a file reads one row of the types the copy's rounds decided (`Owner#name`, or `Owner#name(parameter)` for the type of a parameter, where a `*` in the owner matches a class sigfactory names itself, as `Sigfactory::Specs::Group*L8` for the RSpec group opened on line 8), and its expression is the value the real library gives at run time, written as a literal of Ruby's own classes.
A value of the app's own classes is written as `Instance[%w[...]]`, the names of its class's ancestors as a run showed them, class first, and a member of the type holds it when it names one of them.
`Owner#name(parameter!)` reads what the written signature asks the callers to pass instead, an interface or a class that the body asks for: the value is one that the method takes without an error.
When the type also names an interface, write `Answered[ancestors, methods]`: `methods` maps each public method the object answers to its `Method#parameters`, as a run showed them. The check then asks what RBS::Test asks of an interface.
One copy serves every case of a file.

`variants/` is written by `bin/probe-variants` from three seeds (a method, an instance variable reader, a singleton method); write it again from the seed at the head of each file when the catalog grows.

A writer result of type `Value` is checked against the argument `1` used
by writer cases. For an ordinary method parameter or result, a bare type
variable has no binding in the observation. The verdict is `unknown` if
no concrete alternative accepts the value. This verdict does not count
as a successful value check. Use `::Value` to name a class.

For custom indexed views larger than 10,000 positions, a mismatch in
the sample still gives a hole. A sample with no mismatch leaves that
alternative unknown. This includes custom views returned by Hash#keys.
