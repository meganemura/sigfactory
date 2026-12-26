# frozen_string_literal: true

# Each second path can escape with nil before the final string.
CASES = {
  "modifier" => "return VALUE if flag",
  "case" => "case flag; when true then return VALUE; end",
  "unless" => "return VALUE unless !flag",
  "and" => "flag && (return VALUE)",
  "or" => "!flag || (return VALUE)",
  "each" => "[flag].each { |f| return VALUE if f }",
  "loop" => "while flag; return VALUE; end",
  "rescue" => "begin; raise if flag; rescue; return VALUE; end",
  "ensure" => "begin; 1; ensure; return VALUE if flag; end",
  "nested" => "if flag; if n.zero?; return VALUE; end; end"
}.flat_map do |name, path|
  ['"early"', "nil"].map do |value|
    body = path.sub("VALUE", value)
    source = "class Q\n  def get(x)\n    n = (1 - x).to_i\n    flag = n.zero?\n    #{body}\n    'late'\n  end\nend\n"
    ["#{name} returns #{value}", source, "Q.new.get(1)"]
  end
end.freeze
