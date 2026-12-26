# frozen_string_literal: true

# A caller reads a literal field. The last write decides its value.
CASES = {
  "splat" => "{ title: 'a', **{ title: VALUE } }",
  "merge" => "{ title: 'a' }.merge(title: VALUE)",
  "update" => "{ title: 'a' }.update(title: VALUE)",
  "replace" => "{ title: 'a' }.replace(title: VALUE)",
  "store" => "{ title: 'a' }.tap { |h| h.store(:title, VALUE) }",
  "writer" => "{ title: 'a' }.tap { |h| h[:title] = VALUE }",
  "local" => "h = { title: 'a' }; h[:title] = VALUE; h",
  "alias" => "h = { title: 'a' }; other = h; other[:title] = VALUE; h",
  "copy" => "h = { title: 'a' }.dup; h[:title] = VALUE; h",
  "values" => "{ title: 'a' }.transform_values { VALUE }"
}.flat_map do |name, body|
  ['"b"', "nil"].map do |value|
    source = "class Q\n  def data\n    #{body.sub('VALUE', value)}\n  end\n  def get = data[:title]\nend\n"
    ["#{name} writes #{value}", source, "Q.new.get"]
  end
end.freeze
