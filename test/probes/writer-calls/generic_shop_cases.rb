# frozen_string_literal: true

# What the texts pass to a generated writer is what the variable, its reader,
# and the writer itself hold.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  attr_accessor :parcel_capacity\n  attr_reader :parcel_count\n  def initialize\n    @parcel_capacity = 1\n    @parcel_count = 2\n  end\nend\n",
    "app/models/basket.rb" => "class Basket\n  attr_reader :parcel_capacity\n  attr_writer :parcel_capacity\n  def initialize = @parcel_capacity = 1\n  def reset = self.parcel_capacity = 2\nend\n",
    "app/models/pocket.rb" => "class Pocket\n  attr_reader :parcel_capacity\n  def initialize = @parcel_capacity = 1\nend\n",
    "app/models/has_height.rb" => "module HasHeight\n  attr_writer :height\nend\n",
    "app/models/tall.rb" => "class Tall\n  include HasHeight\n  attr_reader :height\n  def initialize = @height = 1\nend\n",
    "app/models/base_box.rb" => "class BaseBox\n  attr_writer :width\nend\n",
    "app/models/sub_box.rb" => "class SubBox < BaseBox\n  attr_reader :width\n  def initialize = @width = 1\nend\n",
    "app/models/filler.rb" => "class Filler\n  def empty(parcel) = parcel.parcel_capacity = nil\n  def run = empty(Parcel.new)\n  def size(basket) = basket.parcel_capacity = 1.5\n  def go = size(Basket.new)\nend\n"
  }
}.freeze
CASES = [
  ["a caller stores nil", nil, "nil", "Parcel#parcel_capacity"],
  ["the writer gives the nil back", nil, "nil", "Parcel#parcel_capacity="],
  ["a caller stores a float", nil, "1.5", "Basket#parcel_capacity"],
  ["the writer gives the float back", nil, "1.5", "Basket#parcel_capacity="],
  ["another owner", nil, "1", "Pocket#parcel_capacity"],
  ["another reader", nil, "2", "Parcel#parcel_count"],
  ["the writer of a module that the class includes", nil, "%q(high)", "Tall#height"],
  ["the writer of the class above", nil, "%q(wide)", "SubBox#width"]
].freeze
