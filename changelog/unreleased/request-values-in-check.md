- `sigfactory check` reports a String's method called on a value of a request, as `params[:page].to_i`.
  Anyone can send a list there (`?page[]=1`), and the action then fails with a 500.
