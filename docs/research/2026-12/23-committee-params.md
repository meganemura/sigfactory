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

- `coerce_path_params`, `coerce_query_params`, and `coerce_form_params` are on by default. With one off, `"3"` for an `integer` is refused. With `coerce_path_params` off, `committee.path_hash` is empty. `coerce_form_params` holds for a JSON body too.
- With the cast off, `number` gives an `Integer` for the JSON value `3`, so its type is then `Integer | Float`.
- With `coerce_date_times: false`, `date-time` gives a `String`.
- With `ignore_error: true`, a request that failed the check reaches the action. `committee.params` is then nil, but a hash of one source can hold a value that was not checked.

## Where a wrong value gets in

`committee.params` merges the path, the query, and the body into one hash.
The query wins over the body by default, and committee does not refuse a query key that the schema does not name.

- The schema types `v` in the body as `integer`. `POST /plain?v=x` with the body `{"v": 3}` gives `"x"`, with status 200.
- A `v` that is required in the body gives `"x"` in the same way.
- The schema types `v` in the query. With no `v` in the query, an undeclared `v` in the body gives `"x"`.

So `committee.params[:v]` holds the type for a path parameter, which wins the merge, and for a query parameter that is required.
A `GET` with a form body gives the form's value for a query key that is absent.

Each source has a hash of its own that nothing is merged into: `committee.path_hash`, `committee.query_hash`, and `committee.request_body_hash`.
A key that the schema types in one source has that type in the hash of that source, if the middleware ran the check.
`strict_query_params: true` refuses a query key that the schema does not name, and so closes the first two cases.

## The rule, second text

The first text named six conditions. An attack sent 30 requests through a stack that met them, and 20 read a value outside the type.
Most of them came from the request and not from the document: a `HEAD` request, `/items.json`, and a path that another operation of the document matches all reach the same action.
So this text starts from the request, and it covers less: the path and the query. The body of a request has no type here.

A read is `request.env["committee.path_hash"]["k"]`, the same with `committee.query_hash` or `committee.params`, and with `:k` for the key. It is in a method of a controller. Its type is the declared one when all of these hold.

**The check runs, and with known options.**

- **M1.** The booted app's middleware stack holds exactly one `Committee::Middleware::RequestValidation`, of that class itself, and its document is OpenAPI 3. No other middleware of committee that writes the env stands beside it.
- **M2.** Each option that the app gives is on a list: `ignore_error`, `allow_non_get_query_params`, `allow_get_body`, `deserialize_parameters`, and `allow_empty_date_and_datetime` are false, `accept_request_filter` is the default, `allow_query_params` and `coerce_path_params` are true, and the keys of env are the ones the middleware itself holds. Any option that is not on the list takes every type away.
- **M3.** No middleware between the check and the router changes the method or the path. The stack after the check holds only classes on a list of Rails' and Rack's own, without `Rack::MethodOverride`.
- **M4.** The bodies of committee and openapi_parser that this rests on are the ones that were read, as for every contract.

**The operation is known.**

- **O1.** The routes that reach the method are known, as [route reach](22-route-keys-withdrawn.md) finds them. A route with a glob or with another app behind it gives none.
- **O2.** The candidates are the operations of the document, for the method of the route, that some path of the route can match. The parser's match is not modelled: a segment in braces matches any segment, a literal one matches a literal of the same text, with or without a format, or a dynamic segment. Segments are compared from the end, so an app under a prefix counts too. A route for `GET` takes the operations for `HEAD` as well.
- **O3.** The type of a key is the union of what every candidate gives it. A candidate that does not declare the key leaves it untyped.

**The declaration gives a class.** It is read from openapi_parser's own object in the booted app, since the parser prefers the parameter of a path item where the specification prefers the operation's.

- **S1.** The parameter has a `schema` and no `content`. The schema's `type` is one word, and it has no `oneOf`, `anyOf`, `allOf`, `not`, or `$ref` that is left open.
- **S2.** `integer` gives `Integer`, `boolean` gives `bool`, and `string` gives `String`, but for the formats `binary` and `date-time`. `number` gives `Float`. `string` with `date-time` gives `DateTime`, or `String` where `coerce_date_times` is off. Every other schema gives untyped.
- **S3.** With `coerce_query_params` off, only `string` has a type in the query.

**Which hash.**

- **H1.** `path_hash` has each path parameter, and `query_hash` each query parameter.
- **H2.** `committee.params` has a path parameter, since the path wins the merge. It has a query parameter only where every candidate requires it, no path parameter has its name, and `parameter_overwrite_by_rails_rule` is on. A `GET` with a form body puts the form's values there, so a key that the query may lack can hold one.

**When nil goes.**

- **N1.** The hash itself is nil when no operation matched. It loses that nil only where `strict` is on, which ends such a request with status 404.
- **N2.** A key loses its nil where every candidate requires it and none is `nullable`. A path parameter is always there.

**Nothing writes it.**

- **W1.** `request.env[...]` is read in one expression with a literal name and a literal key. A hash that is kept in a variable has no type.
- **W2.** No other text of the app names one of these keys of env but to read a key from it in the same way, `env` is handed to no call by the app's own code that runs after the check, and no controller defines `request`.

## How the cast was run

A script declared 16 schemas, in OpenAPI 3.0 and 3.1, each required and not. It sent 49 queries and 35 path values to each, and each query once more with a form body, by `GET` and by `POST`.
In `path_hash` and `query_hash` every value had the class of the table, and only `binary` let an `Array` and a `Hash` through.
Each option of M2 was then set the other way. With `coerce_path_params: false`, `path_hash` is empty, and with `allow_empty_date_and_datetime: true`, a `date-time` can be `""`.

## What it is worth

The body is where most apps would want the types, and it has none yet.
An app that reads its values through a helper, such as `def api_params = request.env["committee.params"]`, has none either, since a helper runs for many actions.
Whether the rule is worth its code is a question for a real app that reads these hashes.
