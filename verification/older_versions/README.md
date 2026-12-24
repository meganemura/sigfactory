# Types of a library's method on an older version

Two rules asked on 8c193dbe0, and the method bodies of Rails 8.0.5.2 and 7.2.2.1 that went on the reviewed list with them.

## A method that takes fewer optional keywords (`Signatures.fitted`)

`fewer_keywords.rb` asks the rule about seven older shapes.
Six are right. One is not: where the older method takes `**options`, the keyword it does not name still arrives there, and the overload that was written for it is gone, so the call takes the result of another overload.
No shipped member is in that place today. The ones that lose a keyword on 7.2 or 8.0 are `find_each`, `find_in_batches`, `in_batches`, and `update_column`, and none takes `**options`.
Way out: no type where the app's method takes a keyword rest that would swallow what was left out.

`Signatures.overloads_of` reads the type in an interface, where RBS refuses `instance`.
Two shipped types name it. Neither has an optional keyword, so nothing raises today; the next one would stop the run.

Every member that can lose a keyword names its own def among the bodies it stands on, so a default that differs between versions was read with the body.

## The line of `__LINE__` counted from the def

Every `__LINE__` in the Rails gems of 7.2.2.1, 8.0.5.2, and 8.1.4.1 and in the shop's gems is a place for traces, or is compared with a line of the same def (`ActionView::Base#_run`), so no two bodies that share a digest now do different things.
The twelve digests of released versions of Rails that moved were computed again from the gems with the old form and the new one, and agree. Those of 8.2.0.alpha, devise, and rspec-support were not.

## The bodies

All 157 new entries are in the gems with the digest that the list gives, and each was read as a diff against 8.1.4.1.
No claim was found wrong. `Time#since` is the one that gives another class on an older version (a DateTime for seconds that are a String); its note says so, and every type that stands on it is written for a call with no argument.

Not run: a booted app on 7.2 or 8.0.
