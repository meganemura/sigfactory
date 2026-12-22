# Temporary replacement of the Rails application

On 6a8d4c67 an application can call
`Shop::Application.superclass.module_parent.with(application: 7)`.
Restoration after the block does not protect a read during the block.
Treat a potential temporary setter as evidence for the same withdrawal
as a direct assignment. Check both Rails.application and Rails.configuration.
The first must not keep the boot class and the second may now read an
arbitrary config. This is a withdrawal only.

Object#with takes **attributes. An ordinary positional argument cannot
supply that keyword on Ruby 3.4. Keep splats and forwarded arguments
because they can carry keywords. An alias receiver can be Rails, so a
name alone does not exempt it. Unrelated literal keywords alone do not
trigger this rule. Literal method capture can separate the receiver from
the call, so it triggers withdrawal too. Unrelated receivers can lose
precision. Computed dispatch and unchecked code remain assumptions.

A replay of the first revision on Shop passed (six cases, 37 assertions,
four failures to zero). A separate local scan of Ruby files under app,
lib, config, db, test and spec found the following counts of files that
trigger this check before and after excluding plain positional arguments.

| Target | Revision | Files scanned | First | Revised |
| --- | --- | ---: | ---: | ---: |
| Campfire | 8a58768 | 408 | 6 | 0 |
| CodeTriage | b1041cb | 253 | 1 | 0 |
| Lobsters | 264d589 | 513 | 11 | 0 |
| Writebook | 45422f2 | 247 | 0 | 0 |

This measures source matches only. It does not measure typed calls.
