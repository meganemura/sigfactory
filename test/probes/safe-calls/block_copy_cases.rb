# frozen_string_literal: true

# The same spelling can be a new parameter or a captured variable.
CASES = ["[1].map { |v; item| item }.first", "[1].then { |v; item| item }",
         "->(v; item) { item }.call(1)", "[1].map { |v; item| [2].map { item }.first }.first",
         "[1].map { |v; item| item = v if false; item }.first",
         "[1].map { |v; item| item = v; item }.first",
         "[1].map { |v; item| item ||= v; item }.first",
         "[1].map { |v; item| item = item; item }.first",
         "[1].map { |v; item| item = nil; item }.first",
         "[1].map { |v; item| [item].first }.first",
         "[1].map { |item| item }.first", "[1].map { |other| item }.first",
         "[1].then { |item| item.first }", "[1].then { |other| item }",
         "[1].map { |item| [2].map { item }.first }.first", "[1].map { |other| [2].map { item }.first }.first",
         "[item].map { |item| item }.first", "item.then { |item| item }",
         "->(item) { item }.call(1)", "->(other) { item }.call(1)"].product([true, false]).map do |expr, guard_item|
  exit_and_read = guard_item ? "item&.to_s and return 0; copy" : "copy&.to_s and return 0; item"
  body = "item = [1].find { false }; copy = #{expr}; #{exit_and_read}"
  [body, "class Q; def get; #{body}; end; end", "Q.new.get"]
end.freeze
