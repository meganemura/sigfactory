# An initializer loads a file under vendor/, which gives a class method the
# name allocate: that file is the app's as much as one under lib/.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => "class Crating\n  def self.build(on, name) = on.public_send(name)\n\n  def self.fresh = build(Crate, :new)\nend\n",
    "vendor/crating/caller.rb" => "CRATED = Crating.build(Crate, %w[al locate].join)\n",
    "config/initializers/crating.rb" => "Rails.application.config.to_prepare { load Rails.root.join(\"vendor/crating/caller.rb\") }\n"
  }
}.freeze
CASES = [
  ["a crate built by a file under vendor", nil, "nil", "Crate#size"],
  ["the variable of that crate", nil, "nil", "Crate@size"]
].freeze
