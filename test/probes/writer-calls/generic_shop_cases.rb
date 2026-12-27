# frozen_string_literal: true

# What the texts pass to a generated writer is what the variable, its reader,
# and the writer itself hold.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  attr_accessor :parcel_capacity\n  attr_reader :parcel_count\n  def initialize\n    @parcel_capacity = 1\n    @parcel_count = 2\n  end\nend\n",
    "app/models/basket.rb" => "class Basket\n  attr_reader :parcel_capacity\n  attr_writer :parcel_capacity\n  def initialize = @parcel_capacity = 1\n  def reset = self.parcel_capacity = 2\nend\n",
    "app/models/pocket.rb" => "class Pocket\n  attr_reader :parcel_capacity\n  def initialize = @parcel_capacity = 1\nend\n",
    "app/models/filler.rb" => "class Filler\n  def empty(parcel) = parcel.parcel_capacity = nil\n  def run = empty(Parcel.new)\n  def size(basket) = basket.parcel_capacity = 1.5\n  def go = size(Basket.new)\nend\n"
  }
}.freeze
CASES = [
  ["a caller stores nil", nil, "Parcel.new.tap { Filler.new.empty(_1) }.parcel_capacity", "Parcel#parcel_capacity"],
  ["the writer gives the nil back", nil, "Parcel.new.public_send(:parcel_capacity=, nil)", "Parcel#parcel_capacity="],
  ["a caller stores a float", nil, "Basket.new.tap { Filler.new.size(_1) }.parcel_capacity", "Basket#parcel_capacity"],
  ["the writer gives the float back", nil, "Basket.new.public_send(:parcel_capacity=, 1.5)", "Basket#parcel_capacity="],
  ["another owner", nil, "1", "Pocket#parcel_capacity"],
  ["another reader", nil, "2", "Parcel#parcel_count"]
].freeze
