# A call of Ruby's own that is refused for a nil

The rule: a call that the checker refuses only because an argument may be nil keeps the type that the method declares, where the method is one of Ruby's own signatures and every overload that the call's shape reaches returns that one type.

`every_method.rb` calls the public methods of Ruby's classes with a nil, or a plain value, in place of each argument, and compares what comes back with the type the rule keeps. On Ruby 3.4.10 with rbs 4.3.0 it made 52,880 calls of 12,923 methods, and a nil gave a value outside the type in these:

- A nil stands for "not given", and the body of a shorter overload answers: `Array#max(nil)` and `Array#min(nil)` give an element where the overload with a number says a list, `BigDecimal#div(1, nil)` an Integer, `JSON.dump(1, nil, 1)` a String.
- The method gives back what it was given: `CGI.escapeElement`, `CGI.unescapeElement` and their other names, `yaml_tag`, `OptionParser#set_banner`, `#set_program_name`, `#set_summary_indent`, `#set_summary_width`, `#summarize`, `Net::HTTPHeader#set_range`, `URI.register_scheme`.
- There is nothing to say for a nil: `ObjectSpace.allocation_sourcefile`, `allocation_sourceline`, `allocation_class_path`, `allocation_method_id`.
- A writer (`banner = nil`): the value of an assignment is what was given. No type was written for one in the probes.

`plain_cases.rb` holds 47 forms for `bin/probe`. Conditions for the rule:

1. The overloads that the call reaches without the refused arguments return the same type too.
2. The method is one that was run with a nil and gave its type, or none of the names above. `every_method.rb` gives the list again for another Ruby or rbs.

A value that a later call reads out of an object built with a nil is another question: `Net::HTTP.new(nil).address` is nil where the signature says String, with and without this rule.
