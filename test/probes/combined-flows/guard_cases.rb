# frozen_string_literal: true

# The empty search leaves both names nil. The safe call skips the exit.
copies = [
  "other = item",
  "other, = [item]",
  "*, other, spare = [item]",
  "other = [item].first",
  "other = item.itself",
  "other = item.then { |value| value }",
  "other = flag ? item : 1",
  "other = { key: item }.fetch(:key)"
]
exits = ["return 0", "flag ? (return 0) : (return 1)", "raise rescue (return 0)"]
CASES = copies.product(exits, [%w[item other], %w[other item]]).map do |copy, leave, (receiver, read)|
  body = "#{copy}; #{receiver}&.to_s and (#{leave}); #{read}"
  source = "class Q; def get; flag = true; item = [1].find { false }; #{body}; end; end"
  [body, source, "Q.new.get"]
end + copies.map do |copy|
  body = "#{copy}; other&.to_s and return 0; 2"
  source = "class Q; def get; flag = true; item = [1].find { false }; #{body}; end; end"
  ["independent result: #{body}", source, "Q.new.get"]
end
