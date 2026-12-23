# A def that ends with `params.fetch(:key, {}).permit(...)`

`forms.rb DIR` writes one shop a form, each with a typed control beside the odd one: values a request can hold, objects of the app that answer `permit`, changed methods of `ActionController::Parameters`, and the calls after the shape. `RUN` in a file gives the value in a booted shop.

Conditions found by the forms:

- A value that is no Parameters raises at `permit` unless the app's own code answers the name, so a request alone never makes the type false.
- An object of the app may answer `permit` with no `def permit` in the texts: `scope :permit, ->(*) { 1 }`, or a class with `method_missing`. Both hold for `require` as well.
- `ActionController::Parameters.define_method(:slice)` in a method changes the call after the shape. A plain `params.slice(...)` is untyped there, and the shape must be too, for `merge`, `reverse_merge`, `compact`, `slice`, and `except`.
- `require` raises for a blank value, so a relation put into the parameters needs a row to reach `permit`.
