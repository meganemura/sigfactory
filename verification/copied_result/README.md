# How often would a copied method need no helper summary?

Run `ruby check.rb`, then `ruby census.rb GEMS_DIRECTORY` here. Pass the
directory holding installed gem directories. No gem under study is loaded.
The digest covers sorted relative paths, each followed by a zero byte and
the binary SHA256 of its contents. Absent counters mean zero.

With Ruby 4.1.0 and Prism 2.3.0 on the installed Ruby 3.4 gem tree
(`9648d12954b880e605e81e66ff0b9792db3a8e6195201c6e6881bb8b424bd154`),
140 of 4,769 Ruby files under gem lib directories contained the spelling
`module_function`. All 140 parsed.

The scan counts **events**, including repeat copies. Within each plain
module statement list it counts bare definitions after a no-argument
directive until a bare visibility reset (528), inline definitions (7),
and symbol arguments referring to a preceding definition there (212).
It leaves 50 arguments unresolved. It skips dynamic scopes, other files'
definitions and indirect directives. It cannot establish runtime identity,
survival after reopening, or actual visibility.

Of the 747 events, 246 have just one required positional parameter.
Zero have a single expression built only from that parameter, selected
literals (integer, plain string, symbol, nil or boolean), and if expressions
with both arms and a predicate in the same grammar. The fixture checks
positive examples. Even an explicit return or an extra statement falls
outside this test. This narrow subset of the [result model](https://github.com/meganemura/sigfactory/blob/10380fffc88be05a3d110574b57741ed8509d038/verification/lean/CopiedResult.lean)
offers little reason to prioritize a rule on this sample.

For 133 of the 246 the last top-level statement is a Prism CallNode.
Of these, 19 lack an explicit receiver and 15 have a local receiver with
the parameter's name. Before modeling the latter, check for reassignment
and earlier exits. A last statement need not produce every return, and
a matching name need not still hold the original argument. These counts
do not measure generated types or application coverage.
