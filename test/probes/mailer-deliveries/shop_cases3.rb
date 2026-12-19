# The mailer's own class sets a delivery handler or overrides deliver_mail.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper", "  around_deliver { |_, blk| blk.call; :odd }\n  def self.deliver_mail(mail) = :own\n"]
  ],
  "write" => {
    "app/models/delivery_probe.rb" => "class DeliveryProbe\n  def d3 = ReceiptMailer.receipt(Order.first).deliver_now\nend\n"
  }
}.freeze
CASES = [
  ["d3 around_deliver and deliver_mail of its own (control: still the message)", nil, "Instance[%w[Mail::Message]]", "DeliveryProbe#d3"]
].freeze
