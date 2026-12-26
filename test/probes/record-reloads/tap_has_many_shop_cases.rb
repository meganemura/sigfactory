# Two of the reloads end with `tap` on the record, and Rails made the model a
# `tap` of its own: has_many :tap, class_name: "Order".
# [name, nil, run-time value, target]
SHOP = { "insert" => [["app/models/customer.rb", "  normalizes :email", "  has_many :tap, class_name: \"Order\"\n  def r0 = Customer.first!.reload\n\n"]] }.freeze
# What reload gives then is the association's list, as a run of the shop shows.
LIST = %w[Order::ActiveRecord_Associations_CollectionProxy ActiveRecord::Associations::CollectionProxy ActiveRecord::Relation Object].freeze
CASES = [["has_many", nil, "Instance[#{LIST.inspect}]", "Customer#r0"]].freeze
