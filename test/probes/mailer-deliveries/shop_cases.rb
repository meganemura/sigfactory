# Code the app loads that answers a method deliver_now's
# body reaches: Mail::Message#deliver, MessageDelivery#deliver_now, or the
# mailer's delivery handler.
# The values are what Action Mailer 8.1 gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "config/initializers/odd_deliver.rb" => "ActiveSupport.on_load(:action_mailer) do\n  Mail::Message.prepend(Module.new { def deliver = :odd })\nend\n",
    "app/models/delivery_probe.rb" => "class DeliveryProbe\n  def d1 = ReceiptMailer.receipt(Order.first).deliver_now\nend\n"
  }
}.freeze
CASES = [
  ["d1 Mail::Message#deliver prepended", nil, ":odd", "DeliveryProbe#d1"]
].freeze
