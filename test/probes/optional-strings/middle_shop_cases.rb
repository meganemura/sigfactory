# frozen_string_literal: true

# The method has a result even if the optional conversion never runs.
raw = BasicObject.public_instance_methods.to_h { [_1.to_s, BasicObject.instance_method(_1).parameters] }
methods = []
rows = []
["%s if @on", "%s unless @off", "@on && %s", "@off || %s", "@on ? %s : nil"].product(
  ["value.to_s", "value.to_s.size", "value.to_s.strip", '"#{value}"']
).each_with_index do |(guard, read), i|
  name = "show_#{i}"
  methods << "  def #{name}(value); #{guard % read}; 9; end"
  rows << [name, nil, "Answered[['BasicObject'], #{raw.inspect}]", "Message##{name}(value)"]
end
methods << "  def after(value); value.to_s if @on; value.to_s; end"
methods << "  def before(value); value.to_s; value.to_s if @on; 9; end"
SHOP = {
  "write" => {
    "app/models/message.rb" => "class Message\n  def initialize = @off = true\n#{methods.join("\n")}\nend\n"
  }
}.freeze
CASES = rows + %w[before after].map { |name| [name, nil, '"paper"', "Message##{name}(value)"] }
