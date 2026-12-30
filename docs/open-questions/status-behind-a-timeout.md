# When is `$?` known behind a process that was waited for in a block?

## What is unsure

`Timeout.timeout` runs its block once in the same thread, or raises, so `$?` holds a status behind this:

```ruby
Timeout.timeout(5) { Process.wait(out.pid) }
raise line unless $?.success?
```

A pipe of `IO.popen` takes it away again.
Where the pipe closes and its process was waited for before, Ruby waits once more, finds no process, and puts nil back:

```ruby
out = IO.popen(line)
Timeout.timeout(5) { Process.wait(out.pid) }
out.close
$?.success? # NoMethodError for nil
```

## What the code does now

`ChildStatus` (`lib/sigfactory/refusals/child_status.rb`) says nothing of the block of `Timeout.timeout`, so `sigfactory check` refuses `$?.success?` behind it, right or wrong.
A plain `Process.wait(out.pid)` in front of `out.close` counts as a status that is known, so the finding is missed there.

## Why it is not repaired

A repair that takes the block for one that ran has to know the pipe that closes. Two ways to know it were tried:

- Asking for the words `popen`, `wait`, and `close` in a def refuses right code: a comment with one of them, a log file that closes, or another process that was waited for.
- Following the pipe by how the code spells it misses the nil where `wait_for(out.pid)` waits in a method that takes the pid, where `Process.wait` has no argument, and in `[out, err].each(&:close)`. It refuses right code where the two branches of an `if` wait and close, and where a new pipe takes the name of an old one.

## Size

One line of one application, at the commit that the daily measurement pins.

## What would settle it

A status that is known only through such a block could end at the first call that is not on a short list of calls that leave `$?` alone, so any `close`, any block, and any method of the text ends it.
What is known without the block would stay as it is, so nothing that is accepted today would be refused. This was not built.
