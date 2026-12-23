# What a method of Ruby asks of an argument, held to Ruby

`fuzz.rb ROWS.json [REGEX]` calls each method of a table of rows with values of many classes and prints the calls that end although the row refuses the value, or fail although the row says that any value will do. `ROWS.json` is `lib/sigfactory/ruby_places.json`.
`check.rb` runs the findings one by one, and with an argument (`check.rb rails`) those with the quantities and zones of Active Support too.
`run.rb` with `forms.rb`, `forms_k.rb`, or `forms_r.rb` asks which row a call in a booted shop is given (`SIGFACTORY=<checkout> SHOP=<copy of the shop> ruby run.rb FORMS.rb APP`).

At commit b949ea859216bb1b8d9fa57ea8bda575be5e960c these calls end and the table refuses them:

- `file.seek(0, :SET)`, `file.sysseek(0, :SET)`, `File.realpath("/tmp", Object.new)`
- `time.getlocal("+09:00")`, `time.localtime(zone)`, `Time.gm(2026, month)` and `Time.new(text)` with an object that answers `to_str`
- `7.ceildiv(2.seconds)`, `(3/2r) % 2.seconds`, `(3/2r).divmod(2.seconds)`, `1.5.rationalize(1.second)`, `io.timeout = 5.seconds`

At commit 1a22796b3abbe54af61e40311a79de05e79ba325 the table has 428 places. `fuzz.rb` in two halves, about 11.5 million calls on each of Ruby 3.4.10 and 4.0.6, finds no call that ends and is refused: the rows it prints for `Integer#coerce` and `Float#coerce` name values that answer `to_f`, which the row takes. The rows that say any value will do fail for a BasicObject and for an object with a broken `to_s`, `hash`, or `==` of its own.
