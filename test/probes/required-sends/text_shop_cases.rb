# frozen_string_literal: true

# A skipped conversion accepts even a value with no public to_s.
methods = BasicObject.public_instance_methods.to_h { |name| [name, BasicObject.instance_method(name).parameters] }
bare = "Answered[%w[BasicObject], #{methods.inspect}]"
source = +"class TagWriter\n"
cases = []
{
  "short" => "enabled && item.to_s",
  "missing" => "!enabled || item.to_s",
  "early" => "return unless enabled; item.to_s",
  "choice" => "enabled ? item.to_s : nil",
  "guard" => "item.to_s if enabled",
  "reverse" => "item.to_s unless !enabled",
  "match" => "case enabled; when true then item.to_s; end",
  "nested" => "[enabled].each { |on| item.to_s if on }",
  "format" => 'if enabled; "tag-#{item}"; end',
  "value" => 'enabled && { name: "tag-#{item}" }'
}.each do |name, body|
  source << "  def write_#{name}(item, enabled)\n    #{body}\n  end\n"
  target = "TagWriter#write_#{name}(item!)"
  cases << ["#{name} converts", nil, '"abc"', target]
  cases << ["#{name} skips conversion", nil, bare, target]
end
source << "end\n"
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => { "app/models/tag_writer.rb" => source } }.freeze
CASES = cases.freeze
