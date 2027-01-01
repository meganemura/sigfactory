# File fixtures

Active Support gives a test the path to an existing fixture. For example,
`file_fixture("receipt.txt").binread` reads the contents through a Pathname.

## What the gem ships

`ActiveSupport::Testing::FileFixtures#file_fixture` returns `::Pathname` on
normal return. The contract makes no claim about the fixture name or the
contents of the file. It adds nothing to the pipeline sheets.

## What it stands on

The reviewed method assigns the result of `Pathname.new` to a local and
returns that same local if the file exists. The other branch raises.
Neither the directory nor the name can change the type of a normal return.
The constructor must still be Ruby's own. The reader checks for a nearer
Pathname constant in the enclosing modules and for changes in checked
source, including a definition of `raise`. Each class that includes the
module at boot must inherit the original Kernel method. Checked code
that names FileFixtures or mixes in an unknown module could install it on a new host without Kernel,
so the reader stays untyped there.

## What the checks cover

The conformance creates one file in a temporary directory and asks for
that file and for a missing sibling. In Lean, `normal` covers both branches
and failures before the branch for any input. The certificate checks both
observations and rejects a different result for either call.
