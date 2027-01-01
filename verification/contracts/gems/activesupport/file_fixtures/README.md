# Paths to file fixtures on Active Support test cases

On an Active Support test case, `file_fixture("receipt.txt").binread`
reads the contents through a Pathname. The signature belongs to
`ActiveSupport::TestCase` alone. The module that implements the method
can also run on objects without Kernel, where a call to `raise` can return
via `method_missing`. The module keeps its untyped return.

## What it stands on

The reviewed method assigns the result of `Pathname.new` to a local and
returns that same local if the file exists. The other branch raises.
Neither the directory nor the name changes the type of a normal return.
The constructor must still be Ruby's own. The reader checks for a nearer
Pathname constant in the enclosing modules and for changes in checked
source. TestCase and its loaded subclasses must use Kernel's original
`raise`. Checked code that defines another `raise` can take the type away.
A trace hook can write the local after the existence check. The signature
requires the local to keep its value through the return.

## What the checks cover

The conformance uses a test case with its own temporary directory and
asks for an existing file and a missing sibling. In Lean, `normal` covers
both branches and failures before the branch for any input. The theorem
`another_host` shows why the premise about Kernel matters. The certificate
checks both observations and rejects a different result for either call.
