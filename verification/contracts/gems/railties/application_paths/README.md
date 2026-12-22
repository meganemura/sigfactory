# Booted application paths

The root follows the booted application's configuration. Rails finds a
Pathname, stores it in the configuration, and normalizes a replacement
with Pathname.new(value).expand_path. The public path constructs a new
Pathname on every successful read. Before application selection either
method can return nil. Both require the rails_application expansion.

The application_surface members supply the guards for application= and
config=. A replacement application can return an integer from config.root.
The stock root= writer is a positive control because it normalizes its input.
The observation model checks three runtime facts and does not prove that
arbitrary user configurations preserve them.

For root the rails_root expansion additionally checks the bound public
reader, its Rails owner and source, the absence of a Ruby body and the
current @root value at boot. A replacement on the configuration instance
can leave both Rails.application and config intact, so closed: true also
withholds root on possible later definitions in checked code.
