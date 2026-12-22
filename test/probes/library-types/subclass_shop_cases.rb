# Readers of a variable that a subclass never sets: the headers of a
# response whose initialize leaves them out, and the default zone of a
# subclass of Time. Each value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/partial_response.rb" => "class PartialResponse < ActionDispatch::Response\n  def initialize; end\n\n  def read = headers\nend\n",
    "app/models/early_response.rb" => "class EarlyResponse < ActionDispatch::Response\n  def initialize\n    @seen = read\n    super()\n  end\n\n  def read = headers\nend\n",
    "app/controllers/partial_controller.rb" => "class PartialController < ActionController::Base\n  def self.make_response!(request) = PartialResponse.new\n\n  def read = headers\nend\n",
    "app/models/shop_time.rb" => "class ShopTime < Time\n  def self.read = zone_default\n\n  def self.held = zone\nend\n"
  }
}.freeze
CASES = [
  ["headers where initialize leaves them out", nil, "nil", "PartialResponse#read"],
  ["headers before super makes them", nil, "nil", "EarlyResponse#read"],
  ["a controller's headers with such a response", nil, "nil", "PartialController#read"],
  ["the default zone of a subclass of Time", nil, "nil", "ShopTime.read"],
  ["the zone of a subclass of Time", nil, "nil", "ShopTime.held"]
].freeze
