# frozen_string_literal: true

# Follow a block result across a wrapper. A different exit may replace it.
CASES = {
  "tail" => "yield",
  "local" => "value = yield; value",
  "parentheses" => "(yield)",
  "explicit" => "return yield",
  "begin" => "begin; yield; end",
  "tap" => "(yield).tap { |x| x }",
  "then" => "(yield).then { |x| x }",
  "file" => "File.open(File::NULL) { yield }",
  "ensure" => "begin; yield; ensure; 1; end",
  "rescue" => "begin; yield; rescue; raise; end"
}.flat_map do |name, body|
  [false, true].map do |replace|
    extra = replace ? "return :other if block_given?; " : ""
    source = "class Q\n  def wrap\n    #{extra}#{body}\n  end\n  def get = wrap { 'yes' }\nend\n"
    ["#{name} #{replace ? 'replaces' : 'passes'}", source, "Q.new.get", "Q#wrap"]
  end
end.freeze
