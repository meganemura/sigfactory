# RSpec allowance targets and receive matchers

The three definitions inside `Syntax.enable_expect` are installed with
`class_exec` on the example methods module. They take one argument each.
`allow` stores the object in an allowance target. `allow_any_instance_of`
takes a class and makes a different target. `receive` passes the message
and the block to the matcher constructor. The class of the result says
nothing about the result of calling the stubbed method.

The test process checks the installed definitions after the last require.
It also checks that the corresponding classes still use Ruby's constructor.
A nearer constructor in Syntax, a different adapter or a replacement in
an example group can withdraw the type.

The Lean model proves which constructor receives the argument for every
successful call and checks the order of all eighteen observations. The
conformance tries no arguments, one and two, both with and without a block.
