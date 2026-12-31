# Which source range identifies the call?

Run `bundle exec ruby verification/research/call_spans/check.rb` from the root.
The script reads checker reports from a temporary plain Ruby project.
It does not run the example source.

On Ruby 3.4.10, Steep 2.2.0 and scarp 0.4.11, all 20 selected calls
had a unique report on each side. Both checkers gave the same kind and
method declarations at each matched site. Four calls had blocks. Steep
included the block in all four ranges and scarp ended before it in all
four. The fixture has both block delimiters, a command without parentheses
and arguments spanning lines.

For one unchanged file, compare method name and both endpoints in character
coordinates. Try the full expression. For a real block also admit the
range ending at the closing parenthesis, last argument or message, in that
order of availability. Require one matching syntax node across both
alternatives and one report per node in this experiment. The two nested
calls in `"x".strip.strip` start together and arrive in different orders.
Their ends distinguish them.

The String and Integer calls to `unpack1` on a shared line have separate
ranges, even after a multibyte character. Preserve the Integer's missing
method report when considering a rewrite. Conversely, the singleton
override on `s` is still reported as `::String#unpack1` on both sides.
Matching positions cannot establish runtime dispatch. These examples
leave transformed files, generated calls and other syntax untested.
