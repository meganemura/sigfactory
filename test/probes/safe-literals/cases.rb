# frozen_string_literal: true

# A literal other than nil cannot take the short path. An empty array's
# first value or a missing key still can.
CALLS = ["1&.even?", "false&.nil?", "true&.nil?", ":a&.nil?", "'tea'&.empty?",
         "[1]&.empty?", "{a: 1}&.empty?", "1.2&.zero?", "[].first&.nil?", "{a: 1}[:b]&.nil?"].freeze
CASES = CALLS.product(["%s", "return (%s)", "value = %s; value"]).map.with_index do |(call, form), i|
  source = "class Box; def check; #{format(form, call)}; end; end"
  ["safe call #{i}", source, "Box.new.check", "::Box#check"]
end.freeze
