# Which value of committee has the type its OpenAPI schema declares

committee checks a request against an OpenAPI document in a Rack middleware, before Rails runs the action.
It keeps the coerced values in the request's env.
This note says which of them can have a type, from runs of committee 5.7.0 with openapi_parser 2.8.0.
Nothing is built yet.

## What the cast gives

Each declared type got 11 values by the query and 15 by a JSON body, with the default options.
A value that does not fit ends the request with status 400, so the action never sees it.

| Declared | The action sees |
| --- | --- |
| `integer` | `Integer` |
| `number` | `Float`, also for `3` |
| `boolean` | `true` or `false` |
| `string`, and `string` with `format: date` | `String` |
| `string` with `format: date-time` | `DateTime` |
| an array or an object of these | the same types inside |
| any with `nullable: true` | the same, or nil |

A key that the schema does not require can be absent, so its read is nil too.

## What the options change

The app sets the casts and the refusal as options of the middleware.

- `coerce_path_params`, `coerce_query_params`, and `coerce_form_params` are on by default. With one off, `"3"` for an `integer` is refused, so what passes still has the declared type. `coerce_form_params` holds for a JSON body too.
- With the cast off, `number` gives an `Integer` for the JSON value `3`, so its type is then `Integer | Float`.
- With `coerce_date_times: false`, `date-time` gives a `String`.
- With `ignore_error: true`, a request that failed the check reaches the action. `committee.params` is then nil, but a hash of one source can hold a value that was not checked.

## Where a wrong value gets in

`committee.params` merges the path, the query, and the body into one hash.
The query wins over the body by default, and committee does not refuse a query key that the schema does not name.

- The schema types `v` in the body as `integer`. `POST /plain?v=x` with the body `{"v": 3}` gives `"x"`, with status 200.
- A `v` that is required in the body gives `"x"` in the same way.
- The schema types `v` in the query. With no `v` in the query, an undeclared `v` in the body gives `"x"`.

So `committee.params[:v]` holds the type for a path parameter only, and for a query parameter of a GET.
A path parameter wins the merge, and a GET reads no body unless `allow_get_body` is on.

Each source has a hash of its own that nothing is merged into: `committee.path_hash`, `committee.query_hash`, and `committee.request_body_hash`.
A key that the schema types in one source has that type in the hash of that source, if the middleware ran the check.
`strict_query_params: true` refuses a query key that the schema does not name, and so closes the first two cases.

## What the rule must ask

- **C1.** The booted app has the middleware in its stack. Its options say which keys of env it writes and which casts are off.
- **C2.** The route's method and path match an operation of the document. For a path that matches none, `committee.params` is nil.
- **C3.** `ignore_error` is off. With it on, a request that failed the check still reaches the action.
- **C4.** `accept_request_filter` is the default. A filter can let a request pass with no check.
- **C5.** `allow_non_get_query_params` is off. With it on, the form value `v=3` stays `"3"`.
- **C6.** Nothing in the app writes to the hash before the read.
