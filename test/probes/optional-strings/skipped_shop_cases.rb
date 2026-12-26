# frozen_string_literal: true

# A BasicObject can reach the end without ever being asked for to_s.
raw = BasicObject.public_instance_methods.to_h { [_1.to_s, BasicObject.instance_method(_1).parameters] }
methods = []
rows = []
["return unless @ready; %s", "return false if @skip; %s", "@ready && %s", "@skip || %s", "return unless enabled; %s", "@ready ? %s : nil", "%s unless @skip", "on = @ready; return unless on; %s", "@skip ? false : %s", "enabled && %s"].product(
  ["value.to_s", "value.to_s.size", "value.to_s.empty?", "value.to_s.strip", '"#{value}"']
).each_with_index do |(guard, read), index|
  name = "show_#{index}"
  methods << "  def #{name}(value, enabled: false); #{guard % read}; end"
  rows << [name, nil, "Answered[['BasicObject'], #{raw.inspect}]", "KeyHint##{name}(value)"]
end
methods << "  def write(value, enabled) = enabled && value.to_s"
rows << ["write", nil, "Answered[['BasicObject'], #{raw.inspect}]", "KeyHint#write(value)"]
methods << "  def label(value) = value.to_s"
methods << "  def number = 7"
SHOP = {
  "write" => {
    "app/models/key_hint.rb" => "class KeyHint\n  def initialize = @skip = true\n#{methods.join("\n")}\nend\n"
  }
}.freeze
CASES = rows + [["always converts", nil, '"paper"', "KeyHint#label(value)"], ["ordinary", nil, "7", "KeyHint#number"]]
