# Application paths

`Rails.root` and `Rails.public_path` give a `Pathname` in an application that has booted, and so does the `root` of its configuration.

## What it stands on

- `Rails.root` reads the root of the configuration that `Rails.application` keeps.
- `Rails::Application#config` makes that configuration with the folder that `find_root` gives, which is a `Pathname`, or `find_root` raises.
- `root=` puts a new `Pathname` there, or raises before it writes.
- `Rails.public_path` makes a new `Pathname` at each read.
- The booted application answers `root` with Rails' own attribute reader, from a `Pathname` (`rails_root` of `Reflect::EXPANSIONS`).

## Why it is right

`ApplicationPaths.lean` models a configuration under any list of writes. `the_root_is_a_pathname` says that a configuration made with a `Pathname` gives one after all of them. `made_by_hand_it_gives_nil` is the row that fails without that first value: `Rails::Engine::Configuration.new.root` is nil.

## Where the type goes

- A file of the app calls `Rails.application =`, or `config=` or `root=` on what may be such an object.
- A file writes `@root` on a configuration, or puts another `root`, `public_path`, or `Pathname.new` in place, on the class or on one object.
- A file names the class of the configurations, since it may make one by itself.

Both methods give nil where no application was made. The types are written only for an application that has booted.
