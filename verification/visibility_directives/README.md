# Visibility directives are calls

Run from a checkout with the candidate implementation. Pass absolute
paths to the two files here if they live in another checkout.

```sh
bundle exec bin/probe verification/visibility_directives/private_cases.rb
bundle exec bin/probe --env SIGFACTORY_PRIVATE_CLASS_METHODS=1 verification/visibility_directives/class_cases.rb
```

The probe enables inference from bodies. An external call on an unknown
receiver passes an integer that is absent from the local calls on self.
Keeping a narrow type based on local calls requires knowing that the
directive actually changed visibility. Check the lookup at the point
of the directive, including inherited methods and extended modules.
The control leaves visibility alone and uses only the internal call.

An untyped verdict does not exercise the runtime path. Run this check
separately for each file to observe all four values in fresh processes.

```sh
ruby -r ./verification/visibility_directives/private_cases.rb -e '
  CASES.each do |label, source, expression, _|
    pid = fork do
      eval(source)
      value = eval(expression)
      p [label, value]
      exit(value == (label == "control" ? "a" : 5))
    end
    abort unless Process.wait2(pid).last.success?
  end'
```
