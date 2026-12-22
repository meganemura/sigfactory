# An initializer loads a file whose name does not say Ruby, or one in a folder
# named as an installed bundle is, and that file gives a class method the name
# allocate: load takes a file of any name.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/crate.rb" => "class Crate\n  def initialize\n    @size = 1\n  end\n\n  def size = @size\nend\n",
    "app/models/crating.rb" => "class Crating\n  def self.build(on, name) = on.public_send(name)\n\n  def self.fresh = build(Crate, :new)\nend\n",
    "app/models/parcel.rb" => "class Parcel\n  def initialize\n    @weight = 1\n  end\n\n  def weight = @weight\nend\n",
    "app/models/packing.rb" => "class Packing\n  def self.build(on, name) = on.public_send(name)\n\n  def self.fresh = build(Parcel, :new)\nend\n",
    "vendor/crating/caller.rules" => "CRATED = Crating.build(Crate, %w[al locate].join)\n",
    "vendor/packing/ruby/3.4.0/caller.rb" => "PACKED = Packing.build(Parcel, %w[al locate].join)\n",
    "config/initializers/crating.rb" => "Rails.application.config.to_prepare do\n  load Rails.root.join(\"vendor/crating/caller.rules\")\n  load Rails.root.join(\"vendor/packing/ruby/3.4.0/caller.rb\")\nend\n"
  }
}.freeze
CASES = [
  ["a crate built by a file with another extension", nil, "nil", "Crate#size"],
  ["the variable of that crate", nil, "nil", "Crate@size"],
  ["a parcel built by a file under a versioned folder", nil, "nil", "Parcel#weight"],
  ["the variable of that parcel", nil, "nil", "Parcel@weight"]
].freeze
