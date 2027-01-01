# Action Cable server

Only the module function gets a type. A receiver that includes ActionCable
can have an unrelated instance variable with the same name.

The reviewed body reads the cached server or stores the result of
ActionCable::Server::Base.new. The constructor and writers are checked
separately. At boot the module method must still point to the reviewed
instance definition. A truthy cache entry must already be an instance
of that server class. A temporary replacement of the constructor could
otherwise leave an unrelated value behind after the constructor is restored.

The conformance calls the module function twice in a fresh process.
Lean models the empty and populated slots and checks that a second read
returns the same object. The model assumes the constructor produces a
server and no other code changes the slot between calls.
