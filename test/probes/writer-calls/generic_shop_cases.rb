# frozen_string_literal: true

# A caller may pass any value allowed by the generated writer.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  attr_accessor :parcel_capacity\n  attr_reader :parcel_count\n  def initialize\n    @parcel_capacity = 1\n    @parcel_count = 2\n  end\nend\n",
    "app/models/basket.rb" => "class Basket\n  attr_reader :parcel_capacity\n  attr_writer :parcel_capacity\n  def initialize = @parcel_capacity = 1\n  def reset = self.parcel_capacity = 2\nend\n",
    "app/models/pocket.rb" => "class Pocket\n  attr_reader :parcel_capacity\n  def initialize = @parcel_capacity = 1\nend\n"
  }
}.freeze
CASES = %w[Parcel Basket].product(["nil", "false", ":small", "'large'", "[]", "{}", "1.5", "true", "3", "0"]).map do |owner, value|
  ["#{owner} stores #{value}", nil, "item = #{owner}.new; item.public_send(:parcel_capacity=, #{value}); item.parcel_capacity", "#{owner}#parcel_capacity"]
end.concat([
  ["another owner", nil, "Pocket.new.parcel_capacity", "Pocket#parcel_capacity"],
  ["another reader", nil, "Parcel.new.parcel_count", "Parcel#parcel_count"]
]).freeze
