# Format collectors

The object a controller calls `format.html` and `format.json` on, inside `respond_to do |format|`.

## What the gem ships

- The block of `respond_to` takes an `ActionController::MimeResponds::Collector`. The result of `respond_to` stays untyped.
- The collector has the methods the booted app gives it: one for each registered format, `any`, `all`, and `custom`. A format that nothing registers is refused.

## What it stands on

- `respond_to` makes the collector with `Collector.new` and yields it in the same body.
- Ruby's own `new` makes it. Where the booted app or the app's code may answer `new` on the class, the type is left out.
- `Collector` names Action Controller's class in that body. Where the app's code holds that name as a symbol, a string, or an assignment in `MimeResponds`, or gives a computed name to a call that can write a constant after the boot, the type is left out (`lib/sigfactory/late_names.rb`).
- Nothing of the app answers `respond_to` in front of Action Controller's.
- `format_collectors_conformance.rb` calls `respond_to` twice inside a request.

## What Lean proves

- `given_is_made`: after any number of calls, each block got an object its call made.
- `calls_differ`: no two calls share one.
