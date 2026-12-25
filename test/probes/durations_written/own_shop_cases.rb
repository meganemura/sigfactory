# frozen_string_literal: true

# A length of time that code puts into an attribute of the app's own class,
# by each way that the checker gives no call for. No signature of a library
# has a writer of these names, so the rounds have to see the write. Each form
# has a name of its own.
LENGTH = "Instance[%w[ActiveSupport::Duration Object ActiveSupport::Tryable Kernel BasicObject]]"
FORMS = {
  "a plain write" => ["wait_a", "own.wait_a = 1\n    own.wait_a = 1.hour", LENGTH],
  "a write where none was" => ["wait_b", "own.wait_b ||= 1.hour\n    own.wait_b ||= 2", LENGTH],
  "a write in another method" => ["wait_c", "own.wait_c ||= 2\n    longer(own)", LENGTH, "  def longer(own) = own.wait_c = 1.hour\n"],
  "an addition" => ["wait_d", "own.wait_d = 1\n    own.wait_d += 1.hour", LENGTH],
  "with others" => ["wait_e", "own.wait_e = 1\n    own.wait_e, rest = 1.hour, 2", LENGTH],
  "a loop" => ["wait_f", "own.wait_f = 1\n    for own.wait_f in [1.hour] do own.itself end", LENGTH],
  "a send" => ["wait_g", "own.wait_g = 1\n    own.public_send(:wait_g=, 1.hour)", LENGTH],
  "a value that another method gives" => ["wait_h", "own.wait_h = 1\n    own.wait_h &&= length", LENGTH, "  def length = 1.hour\n"],
  "on self" => ["wait_i", "own.wait_i = 1\n    own.lengthen", LENGTH, "", "  def lengthen = self.wait_i &&= 1.hour\n"],
  "no length at all (right)" => ["wait_j", "own.wait_j ||= 2", "2"]
}.freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h do |(_, (name, body, _, more, inner)), at|
    ["app/models/own#{at}.rb", "class Own#{at}\n  class Row\n    attr_accessor :#{name}\n\n#{inner.to_s.gsub(/^(?=.)/, "  ")}  end\n\n#{more}\n  def ask\n    own = Row.new\n    #{body}\n    own.#{name}\n  end\nend\n"]
  end
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, value)), at| [name, nil, value, "Own#{at}#ask"] }.freeze
