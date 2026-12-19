# A prepend of ActionMailer::MessageDelivery in an initializer answers deliver_now.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_deliver.rb" => "Rails.application.config.to_prepare do\n  ActionMailer::MessageDelivery.prepend(Module.new { def deliver_now = :odd })\nend\n",
    "app/models/delivery_probe.rb" => "class DeliveryProbe\n  def d2 = ReceiptMailer.receipt(Order.first).deliver_now\nend\n"
  }
}.freeze
CASES = [
  ["d2 MessageDelivery#deliver_now prepended", nil, ":odd", "DeliveryProbe#d2"]
].freeze
