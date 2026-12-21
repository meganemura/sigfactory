# Which folders does a new Steepfile leave unread?

**Hypothesis.** `sigfactory init` wrote a Steepfile that checks `app/` and
`lib/`. Rails autoloads from any folder in its autoload and eager-load
paths. A class in another folder has a skeleton with no type from its
body, and each caller of it stays untyped too.

**Change.** `init` asks the facts which folders the app autoloads from and
adds each one outside `app/` and `lib/` to the Steepfile it writes. A
folder of tests or factories is left out, since
`Sigfactory.check_tests` decides about those. An app that already has a
Steepfile keeps it, and `init` prints the line to add.

**Result.** Lobsters autoloads from `extras/`. With the folder checked, the
typed slots go from 418 of 1,380 to 435 of 1,384. On the 1,380 slots of
the first run, 16 are won and none is lost. The typed calls go from 6,742
to 7,171. CodeTriage, Writebook, and Campfire autoload from no such
folder, so nothing changes there.

**Reading.** The number of slots grows by four, so the two percentages do
not compare the same set. Compare the two runs slot by slot.

**Open.** A folder that only `require` reaches is still unread. The facts
do not name it.
