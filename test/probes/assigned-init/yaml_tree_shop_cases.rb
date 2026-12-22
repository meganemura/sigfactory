# `to_ruby` of the tree that YAML.parse gives builds an object of any class,
# with whatever the data holds in its variables.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  def initialize\n    @mark = 1\n  end\n\n  def mark = @mark\n\n  def self.start = YAML.parse(\"--- !ruby/object:Parcel\\nmark: one\\n\").to_ruby\nend\n"
  }
}.freeze
CASES = [
  ["an object built from a tree", nil, "\"one\"", "Parcel#mark"],
  ["the variable of that object", nil, "\"one\"", "Parcel@mark"]
].freeze
