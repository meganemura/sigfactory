# Graph data

`add_data` of `SVG::Graph::Plot` and `SVG::Graph::TimeSeries` gives the Array of the graph's data sets, or nil. The elements stay untyped.

## What it stands on

- `Plot#add_data` ends in `@data << conf`, which gives `@data`, and comes back with nil where the new set has no points. `TimeSeries#add_data` ends in `super`.
- `@data` is a new Array in `initialize` and `clear_data`, and in `add_data` where there is none. No other method of the gem writes it, and a file of the application that writes it takes the types away.

## Why it is right

`GraphData.lean` models the variable and the body: `it_gives_the_kept_list` says that the result is the list the graph keeps or nil, and `nil_only_for_an_empty_set` when it is nil.

The other graphs of the gem take `Graph#add_data`, which this contract does not type.

An application gives the method a def of its own in a subclass, and the signatures list that def. So the contract is not closed: only what may answer `Array#<<` in Ruby's place is read in the application's files.
