# A class of the app answers presence itself.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/roster.rb" => "class Roster\n  def presence = 7\nend\n",
    "app/models/desk.rb" => "class Desk\n  def asked = Roster.new.presence\nend\n"
  },
  "insert" => [

  ]
}.freeze
CASES = [["a def of its own", nil, "\"odd\"", "Desk#asked"]].freeze
