- A method that keeps a value under a condition now gets a type, as `@current_user ||= User.find_by(id: session[:user_id]) if session[:user_id]` does: the types of the variable and of the value, with nil for where the condition does not hold.
  The same goes for a bare `return` ahead of the `||=`.
  Before, one such login method left every call on `current_user` unchecked, so a misspelled one went unseen.
- `sigfactory check` refuses no value for the nil of such a method alone, also where the value went on to a variable, a page, or another method, since code behind a login never meets it. It counts what it leaves out, and `sigfactory assumed` lists it.
