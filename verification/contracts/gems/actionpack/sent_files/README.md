# Sent files

What a controller's `send_file(path)` gives: `ActionDispatch::Response::FileBody`, the body that the response made for the path.
A def that ends with `send_file`, such as an action that answers with a picture, then has a type.

## What it stands on

- `ActionController::Instrumentation#send_file` answers first in a controller. It gives what its block gave, which is what the next def gave.
- `ActionController::DataStreaming#send_file` raises for a file it cannot read, sets the headers and the status, and ends with `response.send_file path`.
- `ActionDispatch::Response#send_file` ends with `@stream = FileBody.new(path)`, and an assignment gives the value assigned.

## Why it is right

`SentFiles.lean` models the three defs, each of which may raise first. `a_return_is_the_body` says that a call that returns gives the body made for it, and that the response streams that object.
`certify` holds what the conformance saw to that model.

## Where the type goes

- The app gives a controller another response (`response=`, `set_response!`, a write of `@_response`).
- A class or a module of the app answers `send_file` ahead of Action Pack's, or another `FileBody` stands under the name.

## What it assumes

A controller sends a file inside a request, where dispatch gave it an `ActionDispatch::Response`.
