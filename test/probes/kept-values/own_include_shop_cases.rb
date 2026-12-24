# A list of the app's own answers include? with a number.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/roster.rb" => "class Roster < Array\n  def include?(_) = 7\nend\n",
    "app/models/desk.rb" => "class Desk\n  def asked = \"a\".in?(Roster.new)\nend\n"
  },
  "insert" => [

  ]
}.freeze
CASES = [["a class below Array", nil, "7", "Desk#asked"]].freeze
