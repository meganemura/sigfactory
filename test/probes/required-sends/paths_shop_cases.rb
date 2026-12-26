# frozen_string_literal: true

# A key may reach a read directly or through another method.
# Each pair runs with a string on the path that reads it and an integer
# on a path that skips it. An integer has no public upcase.
paths = {
  "if" => "if enabled; READ; end",
  "unless" => "unless !enabled; READ; end",
  "and" => "enabled && READ",
  "or" => "!enabled || READ",
  "case" => "case enabled; when true then READ; end",
  "return" => "return unless enabled; READ",
  "ternary" => "enabled ? READ : nil",
  "modifier" => "READ if enabled",
  "block" => "[enabled].each { |on| READ if on }",
  "loop" => "while enabled; break READ; end"
}
source = +"class LabelReader\n  def convert(key) = key.upcase\n"
cases = []
{ "direct" => "key.upcase", "forward" => "convert(key)" }.each do |kind, read|
  paths.each do |name, path|
    method = "#{kind}_#{name}"
    source << "  def #{method}(key, enabled)\n    #{path.sub('READ', read)}\n  end\n"
    source << "  def #{method}_required(key, enabled)\n    #{read}\n    #{path.sub('READ', read)}\n  end\n"
    cases << ["#{method} required", nil, '"ab"', "LabelReader##{method}_required(key!)"]
    cases << ["#{method} reads", nil, '"ab"', "LabelReader##{method}(key!)"]
    cases << ["#{method} skips", nil, "7", "LabelReader##{method}(key!)"]
  end
end
source << "end\n"
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => { "app/models/label_reader.rb" => source } }.freeze
CASES = cases.freeze
