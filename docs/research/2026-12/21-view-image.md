# A view-local image_tag result

Campfire 8a58768a with body inference and the joint tag experiment
(234ecb63) has unresolved image calls in both helper exits and compound
expressions. The Rails 8.2.0.alpha implementation ends in
`tag("img", options)`. Standard TagHelper returns a string on normal
completion for this non-nil name. A class including AssetTagHelper can
supply its own tag returning an integer. A module-wide contract would
then give the wrong result.

Try SIGFACTORY_VIEW_IMAGE=1 alongside SIGFACTORY_VIEW_TAGS=1. Require
the existing tag evidence, a public Action View image_tag with one
required and one optional positional parameter, and no competing
visible helper or controller export. Emit a String result on the
view interface only. The app can still change lookup through indirect
includes, prepends or runtime changes. Version and method shape alone
cannot establish implementation identity. H_image assumes standard
dispatch through tag and html_safe. It is unproved and stays off.

The Shop generation test passed 28 assertions including parsed RBS,
an unchanged asset module, disabled flags and replacement cases.
Measure the application exits separately from interface lines. The
checker may prefer the inherited signature or lose the result at a
later call. No default gain or verified result is claimed. Verify
was asked to review the dispatch premise on sigfactory-1552.

Re-rendering saved tag-exits facts with an isolated synthetic builder
produced 26 interfaces with H_image. These are scaffolding and count
for zero application declarations by themselves.
