# What `params[:id]` is in a concern

A controller's `params` holds the keys that every route to its reads gives. `run.rb` has `index` read `params[:id]`, whose path has no `:id`, most often through a concern, beside a `show` that has one. The value is nil there, or whatever the query says.

At 801cd0e9 the wrong ones are the same as on main: a concern under `lib/` or `config/`, whose text is not read (`inlib`, `inlibof`, `inconfig`), and `params` handed to another method of the controller, which reads the key there (`handon`, `handonown`). `extended`, `bylocal`, `bythen`, `byivar`, `bymethod`, and `toobject` hold the whole app, the control with it.
