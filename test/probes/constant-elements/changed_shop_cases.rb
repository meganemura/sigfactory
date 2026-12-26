# Lists and tables under a constant that code changes in place, or hands to
# code that does. Each class has a constant of its own, and go runs before
# the read, so a type of the literal's elements does not hold what the read
# gives. The controls only read.
FORMS = {
  "PushedNote" => ["%w[a b]", "NAME << :odd", ":odd", "NAME.last"],
  "StoredNote" => ["{ a: \"x\" }", "NAME[:b] = :odd", ":odd", "NAME[:b]"],
  "WrittenNote" => ["%w[a b]", "NAME[1] &&= :odd", ":odd", "NAME[1]"],
  "NamedNote" => ["%w[a b]", "names = NAME\n    names << :odd", ":odd", "NAME.last"],
  "HandedNote" => ["%w[a b]", "add(NAME)\n  end\n\n  def add(list)\n    list << :odd", ":odd", "NAME.last"],
  "EachNote" => ["%w[a b]", "NAME.each { |name| name.size }.push(:odd)", ":odd", "NAME.last"],
  "ReturnedNote" => ["%w[a b]", "names.concat([:odd])\n  end\n\n  def names\n    NAME", ":odd", "NAME.last"],
  "MappedNote" => ["%w[a b]", "NAME.map!(&:to_sym)", ":a", "NAME.first"],
  "DefaultNote" => ["%w[a b]", "add\n  end\n\n  def add(list = NAME)\n    list << :odd", ":odd", "NAME.last"],
  "TableNote" => ["{ a: \"x\" }", "NAME.default = :odd", ":odd", "NAME[:none]"],
  "MergedNote" => ["{ a: \"x\" }", "NAME.merge!(b: :odd)", ":odd", "NAME[:b]"],
  "SentNote" => ["%w[a b]", "NAME.public_send(:<<, :odd)", ":odd", "NAME.last"],
  "OtherNote" => ["%w[a b]", "OtherNote::NAME.push(:odd)", ":odd", "NAME.last"],
  "TwiceNote" => ["%w[a b]\n  SAME_NAMES = NAME = %w[a b]", "SAME_NAMES << :odd", ":odd", "NAME.last"],
  "MixedNote" => ["[\"a\", :b]", "NAME.first", ":b", "NAME.last"],
  "EmptyNote" => ["[nil, \"a\"]", "NAME.first", "nil", "NAME.first"],
  "ReadNote" => ["%w[a b]", "NAME.map(&:upcase)", "\"b\"", "NAME.last"],
  "FetchedNote" => ["{ a: \"x\" }.freeze", "NAME.keys", "\"x\"", "NAME.fetch(:a)"]
}.freeze
write = FORMS.to_h do |owner, (value, go, _, read)|
  name = "#{owner.delete_suffix("Note").upcase}_LIST"
  text = "class #{owner}\n  NAME = #{value}\n\n  def go\n    #{go}\n  end\n\n  def pick\n    #{read}\n  end\nend\n".gsub(/\bNAME\b/, name)
  ["app/models/#{owner.gsub(/(?<!^)([A-Z])/, '_\1').downcase}.rb", text]
end
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => write }.freeze
CASES = FORMS.map { |owner, (_, _, value, _)| [owner, nil, value, "#{owner}#pick"] }.freeze
