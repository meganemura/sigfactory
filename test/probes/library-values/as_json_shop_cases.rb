# frozen_string_literal: true

# `as_json` of Ruby's own classes in a Rails app. The signature of the json
# library declares what `json/add/symbol` and its like give, which no app
# requires, and Active Support gives another value.
# name => [body, what it gives]
FORMS = {
  "of a Symbol" => [":a.as_json", "\"a\""],
  "of a Range" => ["(1..2).as_json", "\"1..2\""],
  "of a Regexp" => ["/a/.as_json", "\"(?-mix:a)\""],
  "of a Rational" => ["Rational(1, 2).as_json", "Rational(1, 2)"],
  "of a Complex" => ["Complex(1, 2).as_json", "Complex(1, 2)"],
  "of a Set" => ["Set[1].as_json", "[1]"],
  "of a Time" => ["Time.at(0).as_json", "\"1970\""],
  "of a Date" => ["Date.new(2024, 1, 1).as_json", "\"2024-01-01\""],
  "of an Exception" => ["StandardError.new(\"a\").as_json", "\"a\""],
  "of a class below one" => ["DateTime.new(2024, 1, 1).as_json", "\"2024\""],
  "of a BigDecimal" => ["BigDecimal(\"1\").as_json", "\"1.0\""],
  "of a Struct" => ["Struct.new(:a).new(1).as_json", "{ \"a\" => 1 }"],
  "what a key of it gives" => [":a.as_json.fetch(\"s\", 1)", "1"],
  "to_json of a Symbol (right)" => [":a.to_json", "\"a\""]
}.freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h { |(_, (body, _)), at| ["app/models/line#{at}.rb", "class Line#{at}\n  def value\n    #{body}\n  end\nend\n"] }
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value, "Line#{at}#value"] }.freeze
