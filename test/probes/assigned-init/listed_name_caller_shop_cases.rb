# An initializer runs every file of a folder under vendor/ that a pattern
# lists, so no text names the file, whose ending does not say Ruby. It gives a
# class method the name allocate.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => "class Crating\n  def self.build(on, name) = on.public_send(name)\n\n  def self.fresh = build(Crate, :new)\nend\n",
    "vendor/crating/late caller.rules" => "CRATED = Crating.build(Crate, %w[al locate].join)\n",
    "config/initializers/crating.rb" => "Rails.application.config.to_prepare do\n  Dir[Rails.root.join(\"vendor/crating/*.rules\").to_s].each { |file| load file }\nend\n"
  }
}.freeze
CASES = [
  ["a crate built by a file that a pattern lists", nil, "nil", "Crate#size"],
  ["the variable of that crate", nil, "nil", "Crate@size"]
].freeze
