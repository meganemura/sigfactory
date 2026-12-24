# Request values

What a controller reads from the parameters of a request: `params[:token]`, `params[:parcel][:label]`, and either with `.presence`.

## What it gives

The value is a String, an Integer, a Float, `true`, `false`, `nil`, an Array, an uploaded file, or `ActionController::Parameters`, whatever the request holds.

| The way in | What it brings |
| --- | --- |
| a query, a form | a String, `nil`, an Array, Parameters |
| a multipart body | an uploaded file too |
| a JSON body | an Integer, a Float, `true`, and `false` too |
| a segment of the path | a String |

The elements of an Array have no type here.

## What the gem ships

The contract writes no signature. It ships as `forwards "ActionDispatch::Http::Parameters#parameters"`.
Where a method of the app is handed such a value, as `Token.redeem(params[:token])` does, the gem gives the parameter these classes, joined with what the other callers hand it (`lib/sigfactory/request_values.rb`).
The read in the controller stays untyped. A controller asks the value for the methods of a String all the time, and a type there would refuse each such line.
Where the checker refuses the body of the method for one of the classes, the parameter stays untyped as it was.

## What it stands on

- The marker lines of `stands_on` in the locked Action Pack and Active Support: every body between the request and the read. The query and the form become pairs of texts and files, a JSON body goes through `ActiveSupport::JSON.decode`, the three are joined, and `Parameters#[]` turns a Hash into Parameters.
- What the booted app holds, which the gem asks (`Reflect.other_holders`): Rails' own parser for JSON and no other, `ActiveSupport.parse_json_times` off, the builder of Rails, and the json gem behind `JSON.parse`.
- What the app's texts say: no place writes the parameters under the key (`lib/sigfactory/request_writes.rb`), or the query and the body, or gives a controller test a parser of its own (`lib/sigfactory/request_values.rb`). The text of the routes counts too, since a route may stand under a condition that the booted app did not meet.
- What the booted app says of its routes and its gems: a default of another class that a route gives (`Reflect.odd_defaults`), and a gem's method on a controller that writes the parameters (`Reflect.library_writes`). A gem's own class that is handed them and only reads them, as Devise's sanitizer does, is no write until a text of the app opens it.
- `request_values_conformance.rb` sends queries, forms, files, JSON bodies, and paths through a controller of its own, among them texts that a parser of times or of classes would read as another object, and says of which class each value was.

## What Lean proves

`RequestValues.lean` models a request as a tree that a query, a form, a path, or a JSON text builds.

- `read_is_of_a_listed_class`: for every path, query, and body, every read that comes back gives a value of one of the listed classes, however many keys it reads.
- `a_leaf_of_another_class_comes_out`: what another parser or code of the app puts in comes out, so the gem has to ask for both.
- `agrees_sound`: the checker that `certify` asks about one run lets no other class through.

## What it assumes

No middleware of a gem writes a value of another class into the parameters of a request, and no gem puts a module in front of a method that reads them.
A gem's method that a controller answers is read, as said above, for each place that names the parameters. One that writes them through the whole `env` of the request is not seen.
