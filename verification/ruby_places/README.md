# What a method of Ruby asks of an argument, held to Ruby

`fuzz.rb ROWS.json [REGEX]` calls each method of a table of rows with values of many classes and prints the calls that end although the row refuses the value, or fail although the row says that any value will do. `ROWS.json` is `lib/sigfactory/ruby_places.json`.
`check.rb` runs the findings one by one, and with an argument (`check.rb rails`) those with the quantities and zones of Active Support too.
`run.rb` with `forms.rb`, `forms_k.rb`, or `forms_r.rb` asks which row a call in a booted shop is given (`SIGFACTORY=<checkout> SHOP=<copy of the shop> ruby run.rb FORMS.rb APP`).

At commit b949ea859216bb1b8d9fa57ea8bda575be5e960c these calls end and the table refuses them:

- `file.seek(0, :SET)`, `file.sysseek(0, :SET)`, `File.realpath("/tmp", Object.new)`
- `time.getlocal("+09:00")`, `time.localtime(zone)`, `Time.gm(2026, month)` and `Time.new(text)` with an object that answers `to_str`
- `7.ceildiv(2.seconds)`, `(3/2r) % 2.seconds`, `(3/2r).divmod(2.seconds)`, `1.5.rationalize(1.second)`, `io.timeout = 5.seconds`
