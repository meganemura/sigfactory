# Where two rules meet

`meet_cases.rb` hands 23 kinds of value into a class by 12 ways, 276 cases for `bin/probe`. None was wrong at 2a6471d54, but only 21 had a type: most of the ways leave the variable untyped even for a plain Integer, so those lines say nothing about the values.

`bin/probe-variants` puts a line with `instance_eval(&blk)` into each case it writes. At 1c4ae4306 that line alone makes the target untyped, the control too, so a run of its cases as written proves nothing. With the line taken out of the cases that do not use it, 311 cases on 12 seeds gave no wrong type, and the control had a type on 8 of the seeds.
