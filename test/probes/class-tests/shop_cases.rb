# frozen_string_literal: true

# A value with no type that passes a test for a class it is not of. In a
# Rails app a TimeWithZone says that it is a Time and a Duration that it is
# what its number is, and Mime::NullType says that it is nil. A probe tells a
# value by its class, so each def gives what the object is.
# [name, nil, run-time value, target]
FORMS = {
  "is_a? Time" => ["v.is_a?(Time) ? v : 1", nil],
  "Time ===" => ["Time === v ? v : 1", nil],
  "when Time" => ["case v\n    when Time then v\n    end", nil],
  "in Time" => ["case v\n    in Time then v\n    else 1\n    end", nil],
  "in a pattern" => ["return 1 unless v in { at: Time }\n    v", nil],
  "a guard" => ["return 1 unless v.is_a?(Time)\n    v", nil],
  "another name" => ["v.is_a?(Moment) ? v : 1", nil],
  "is_a? Integer" => ["v.is_a?(Integer) ? v : nil", nil],
  "kind_of? Numeric" => ["v.kind_of?(Numeric) ? v : nil", nil],
  "instance_of? Integer" => ["v.instance_of?(Integer) ? v : nil", nil],
  "what the test lets a call give" => ["v.is_a?(Integer) ? v + 1 : 0", nil],
  "nil?" => ["v.nil? ? v : 1", nil],
  "nil? under a guard" => ["return 1 unless v.nil?\n    v", nil],
  "not nil?, the other branch" => ["!v.nil? ? 1 : v", nil],
  "nil? and" => ["v.nil? && v", nil],
  "when Integer (right)" => ["case v\n    when Integer then v\n    end", "1"],
  "a string (right)" => ["v.is_a?(String) ? v : nil", "\"a\""],
  "nil? that gives another value (right)" => ["v.nil? ? 0 : 1", "1"],
  "nil? whose other branch may raise (right)" => ["if v.nil?\n      nil\n    elsif v.is_a?(String)\n      v\n    else\n      raise \"odd\"\n    end", "\"a\""],
  "nil? whose other branch raises, read after" => ["if v.nil?\n      1\n    else\n      raise \"odd\"\n    end\n    v", nil],
  "a typed value (right)" => ["w = [1, \"a\"].first\n    w.is_a?(Integer) ? w : 0", "1"]
}.freeze
SHOP = {
  "write" => {
    "config/initializers/moment.rb" => "Moment = Time\n",
    **FORMS.values.each_with_index.to_h { |(body, _), at| ["app/models/other#{at}.rb", "class Other#{at}\n  def ask(v)\n    #{body}\n  end\nend\n"] }
  }
}.freeze
# A form that is no longer untyped gives Object.new here, which no type holds.
CASES = FORMS.each_with_index.map { |(name, (_, value)), at| [name, nil, value || "Object.new", "Other#{at}#ask"] }.freeze
