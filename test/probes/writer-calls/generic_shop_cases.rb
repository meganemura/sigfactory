# frozen_string_literal: true

# A caller may pass any value allowed by the generated writer.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  attr_accessor :size\n  attr_reader :count\n  def initialize\n    @size = 1\n    @count = 2\n  end\nend\n",
    "app/models/basket.rb" => "class Basket\n  attr_reader :size\n  attr_writer :size\n  def initialize = @size = 1\n  def reset = self.size = 2\nend\n",
    "app/models/pocket.rb" => "class Pocket\n  attr_reader :size\n  def initialize = @size = 1\nend\n"
  }
}.freeze
CASES = %w[Parcel Basket].product(["nil", "false", ":small", "'large'", "[]", "{}", "1.5", "true", "3", "0"]).map do |owner, value|
  ["#{owner} stores #{value}", nil, "item = #{owner}.new; item.public_send(:size=, #{value}); item.size", "#{owner}#size"]
end.concat([
  ["another owner", nil, "Pocket.new.size", "Pocket#size"],
  ["another reader", nil, "Parcel.new.count", "Parcel#count"]
]).freeze
