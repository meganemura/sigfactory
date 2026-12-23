# Private parameters typed from callers, with sends that have a settled name

Each folder is one booted copy of the shop, since one unsettled send opens every method. `k1` is the control. The case asks for a parameter, `Owner#method(name)`, which `bin/probe` takes with this change:

    @@ -499,7 +499,8 @@
         owner, separator, member = target.partition(/[#@.]/)
         owner = "::#{owner.delete_prefix("::")}"
         rows =
    -      if separator == "@" then results["variables"].select { _1["name"] == "@#{member}" }
    +      if member.end_with?(")") then results["parameters"].select { _1["method"] == member[/\A[^(]+/] && _1["parameter"] == member[/\((\w+)\)/, 1] }
    +      elsif separator == "@" then results["variables"].select { _1["name"] == "@#{member}" }
           else results["methods"].select { _1["name"] == member && _1["singleton"] == (separator == ".") }
           end
         rows.find { File.fnmatch?(owner, _1["owner"]) }

    SIGFACTORY_SEEN_CALLERS=1 bundle exec bin/probe --env SIGFACTORY_SEEN_CALLERS=1 --checker scarp verification/seen_callers/Sd1

`G` and `F` run without the switch. At commit 75b524f21df8607906b97eb333644f1f97e76d5c with scarp, these are a HOLE: Sd1, Sd3, Sd4 (the settled name is a method that takes a name, or `new`), Sb1, Sb6 (a string of code writes the parameter), Sa7 (a string with a filled part calls the relay), E (another call by a computed name on the line), Sa10 (a keyword written twice), Sj2 (a command line in backticks). In `G`, g1, g16, and g19 are; g11, g17, and g20 state a value that no run gives and do not count. All of `F` is a HOLE but its control, which gets no type there.
The other folders were run at 07e4922e alone.

At commit ff3ed54d6d48c8d8245de44feae2b23294ab47c6 with scarp, every form above goes without a type. In `F` and `G` one form opens the others, so `each/` holds each of theirs alone: g11, g17, and g20 are typed there and state a value that no run gives, as before.

New at that commit, one shop a file, each with the class `K0a` as the control. `RUN` is the expression that shows the value in a booted shop. `bin/probe` takes `Owner#method(name)` by itself now.

- `relays/`: other ways to give a relay its name (super, `[]` and a writer with no call node, `===` of a case, `method_missing`, `method_added`, a splat, `**`, a view, a Rake file, YAML), and names given in part. All go without a type but h13.
- `class_relays/`: the relay is a class method, reached through another way than its constant. All go without a type; `s0` is the control.
- `library_macros/`: a method of a library takes the name of a private method and calls it with an argument. r2, r5 (`validates :a, with: name`), r6 (`rescue_from ..., **OPTS`), and r8 (`has_many ..., before_add: name`) are a HOLE there and on main at 57a1d3f0. r3 and h13 pass such a macro through a relay: a HOLE with the switch, and no type on main.
