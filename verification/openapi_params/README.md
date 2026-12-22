# Values that committee hands to an action, and their declared types

committee checks a request against an OpenAPI document and keeps the cast values in the request's env.
A rule on paper gives a read of those hashes the type that the document declares.
`ways.rb` keeps the rule's conditions as they are worded, sends 30 requests through committee 5.7.0 with openapi_parser 2.8.0, and compares what the action reads with that type.
20 of the 30 differ.
Eight of the rows run a Rails 8.1 app, since they ask how a request finds its action.

## What the type stands on

1. The check ran on this request.
2. It read the operation that the type comes from.
3. It looked at this source of the request.
4. The class it lets through is the one the type names.
5. Nothing writes to the hash after it.

The rule states 5 and parts of 1 and 4. The rows that differ fall into the other parts.

## The condition for each

**The hash can be nil in any action (1).**
Rails sends a `HEAD` request to the action of `GET`, and a route takes `/items.json` as well as `/items`.
The document names neither, so committee passes the request on with no hash.
A second route to the same action does the same.
A condition on the route cannot see this, since it is the request that must match.
With `strict: true` all three end with status 404.
So the hash has nil in its type unless `strict` is on.

**Another operation can match (2).**
The document has `/items/search` and `/items/{id}`, and the app routes only `/items/:id`.
A request for `/items/search` reaches `show`, checked as the search.
`strict` does not help.
So a key has a type only where every operation of the same method that a path of the action's routes can match gives it the same type.
The same holds for a middleware that changes the method or the path after the check: with committee in front of `Rack::MethodOverride`, a `POST` is checked as `post` and reaches the action of `PATCH`.

**Two checks can write one hash (2).**
Two middlewares with two documents write the same keys of env, and the last one stands.
So one middleware in the stack writes each key that the rule reads.

**The body is not always checked (3).**
- committee does not check the body of a `DELETE`, a `HEAD`, or a `TRACE`, and still keeps it in the hash. So the body has types only for `POST`, `PUT`, `PATCH`, `OPTIONS`, and `QUERY`.
- An operation can name several media types, each with its own schema. So a key takes the union over all of them, and has no type where one of them is not an object: a text body makes the hash a `String`.
- With `check_content_type: false`, a body of any other media type passes with no check. So the option is on.
- `requestBody` is optional unless it says `required: true`. A key that its schema requires is then nil where no body was sent. So the nil goes only where both say `required`.
- The hash of a form is Rack's own, with text keys. A read by a symbol gives nil for every key. So the type goes to a read by a string, or the symbol keeps nil. The three other hashes answer both.

**The schema that is checked is the parser's (4).**
- Where a path item and its operation declare one name, openapi_parser checks the one of the path item. The specification says that the operation's wins. So the rule asks the parser's own object in the booted app, and does not read the document again.
- A parameter with `content` in place of `schema` is not checked.

**A class outside the table (4).**
- `format: binary` lets any value through: a `Hash` for a file, an `Integer` of a JSON body.
- `allow_empty_date_and_datetime: true` gives `""` for a `date-time`.
- In OpenAPI 3.1 with the cast off, `integer` lets the `Float` 3.0 through. The note says that a value keeps its declared type with the cast off, and that holds for 3.0 alone.
- In OpenAPI 3.1 a type can be a list, and the text `"3"` stays text where the list has `string`.

So the table is a list of what has a type: a single word for the type, no composition, no `binary`, and `date-time` only without that option. Every other schema gives untyped.

**`committee.params` of a `GET` (3).**
A path parameter of the same name wins over the query. So a query key has its type there only where the path has no such name.

## A side effect on other rules

The check of a form writes the cast values into Rack's own form hash.
`Rack::Request#params["v"]` is then the `Integer` 3, and no more the text `"3"`.
Rails 8.1 builds its own `params` from the pairs of the form, so `params[:v]` there is still text.
Code that reads a form through Rack, as Sinatra does, sees the cast value.

## Run

```bash
bundle exec ruby verification/openapi_params/ways.rb            # with rails, committee in the bundle
STRICT=1 bundle exec ruby verification/openapi_params/ways.rb   # 17 of 30 differ
FIRST=1 bundle exec ruby verification/openapi_params/ways.rb    # the check in front of Rails' own middleware
```
