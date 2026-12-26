# What `params[:id]` is in a concern

A controller's `params` holds the keys that every route to its reads gives. `run.rb` has `index` read `params[:id]`, whose path has no `:id`, most often through a concern, beside a `show` that has one. The value is nil there, or whatever the query says.

At 801cd0e9 the wrong ones are the same as on main: a concern under `lib/` or `config/`, whose text is not read (`inlib`, `inlibof`, `inconfig`), and `params` handed to another method of the controller, which reads the key there (`handon`, `handonown`). `extended`, `bylocal`, `bythen`, `byivar`, `bymethod`, and `toobject` hold the whole app, the control with it.

`two_defs_cases.rb` (`FORM=right`, `alias`, `own_super`, and so on; one shop each) has two concerns with a private def of one name, the second of which leads to the first where no `:id` is given. The forms `two...` of `run.rb` have both in one controller. At e807400ce none is wrong.

At 1a35ad721, 644293bb9, and ddb6bd0da (each with `righta` typed beside it) `plain` is wrong too: a module under `app/controllers/concerns/` that one controller includes. `index` calls `find_plain`, which is written `-> ::String`; Rails gives nil for `/plains` and `["x"]` for `/plains?id[]=x`. `inlib` is wrong in the same way. `ofown`, `nested`, and `above` are untyped.
