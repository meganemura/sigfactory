# frozen_string_literal: true

# A reader of Ruby's library that is read again after a change through another
# local. The checker holds what a condition learned of the first read, and
# forgets it only after a call on the same local. Each form reads the host in
# another way before the change, and the second read gives nil.
FORMS = {
  "passed" => "note(uri.host)",
  "written to a local" => "name = uri.host",
  "a method that asks nothing" => "return \"\" if uri.host.to_s.empty?",
  "a method on it in a condition" => "return \"\" if uri.host.empty?",
  "in a text" => "return \"\" if \"\#{uri.host}\" == \"b\"",
  "in a list" => "return \"\" unless [uri.host]",
  "in a block" => "return \"\" if [1].none? { uri.host }",
  "passed in a condition" => "return \"\" if note(uri.host) == 2",
  "in an arm" => "return \"\" unless (rand < 2 ? uri.host : 1)",
  "a condition" => "return \"\" unless uri.host",
  "a local in a condition" => "return \"\" unless (name = uri.host)",
  "nil?" => "return \"\" if uri.host.nil?",
  "== nil" => "return \"\" if uri.host == nil",
  "is_a?" => "return \"\" unless uri.host.is_a?(String)",
  "===" => "return \"\" unless String === uri.host",
  "case" => "case uri.host\nwhen String then 1\nelse return \"\"\nend",
  "case with no subject" => "case\nwhen uri.host then 1\nelse return \"\"\nend",
  "case, a pattern" => "case uri.host\nin String then 1\nin nil then return \"\"\nend",
  "in" => "return \"\" unless uri.host in String",
  "=>" => "uri.host => String",
  "&." => "return \"\" unless uri.host&.empty? == false",
  "||" => "uri.host || (return \"\")",
  "&&" => "uri.host && note(1) || (return \"\")",
  "or-write" => "uri.host ||= \"a\"",
  "present by hand" => "raise unless !uri.host.nil?",
  "while" => "while uri.host.nil?\n  return \"\"\nend",
  "until" => "until uri.host\n  return \"\"\nend"
}.freeze
TEXT = ->(form, change) { "require \"uri\"\nclass Q\n  def get\n    uri = URI::HTTP.build(host: \"a\")\n    other = [uri].fetch(0)\n#{form.lines.map { "    #{_1}" }.join}\n    #{change}\n    uri.host\n  end\n\n  private\n\n  def note(it) = 1\nend\n" }
CASES = FORMS.flat_map do |name, form|
  [
    ["#{name}, a call on what may be nil", TEXT.(form, "other.path.downcase"), "Q.new.get", "Q#get"],
    [name, TEXT.(form, "other.host = nil"), "Q.new.get", "Q#get"],
    ["#{name}, a path written", TEXT.(form, "other.path = \"/a\""), "Q.new.get", "Q#get"]
  ]
end.freeze
