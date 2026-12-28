# Business Shop

Run from the repository root on Linux with Ruby 3.4.10. Install the
repository bundle and this application's bundle separately. Use a disposable
PostgreSQL server and a role that can create databases. The command creates
a randomly named database, loads the schema in a temporary copy of the
application and drops that database even if the check fails.

```sh
bundle install
(cd verification/business_shop && bundle install)
bundle exec bin/business-shop
```

Set PGHOST and PGUSER as needed. The maintenance database is postgres.
Add `--why` to list the untyped places after the measurements.

The first line reports typed results, parameters and instance variables
using the same inventory as Samples. Interfaces are counted separately
from concrete types and do not increase the numerator. The clock starts
with a cold check and stops after measuring the signatures. Database setup
and the optional explanations are outside that interval.

Each deliberate error has a `# bug:` marker beside its call. The command
prints the file and line of each marker, including those the checker missed.
It matches the method name as well as the line. A diagnostic elsewhere,
a different error on the same line or a missing expected detection fails
the job. When a new detection is confirmed, move its method name into
`EXPECTED` in the command.

The dispatch note looks up an order by reference. An inactive customer is
hidden by the default scope, so the recipient can be absent. A blank note
falls back to pickup instructions. The customer history orders references
by start time and passes the requested count to the association's limit.

An order can have several invoice lines. The item count sums stored
quantities. The invoice lists saved lines in ascending ID order. Its subtotal
is calculated in Ruby and can include unsaved changes to loaded lines.
The total adds shipping once. All amounts are in whole cents.
