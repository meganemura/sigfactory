# frozen_string_literal: true

CASES = {
  "range" => "(0...24).map { |hour| Time.utc(2000, 1, 1, hour) }",
  "array" => "[1, 2].map { |n| n.to_s }",
  "break" => "[1, 2].map { |n| break :done if n == 2; n.to_s }",
  "next" => "[1, 2].map { |n| next if n == 2; n.to_s }",
  "growth" => "xs = [1]\n    xs.map { |n| xs << 's' if n == 1; n }"
}.map do |label, body|
  [label, "class Q\n  def get\n    #{body}\n  end\nend\n", "Q.new.get", "Q#get"]
end.freeze
