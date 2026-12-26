# A module of a Rails app whose self type the facts give, handed to an object of
# another class while the app runs: the class its known holders share says
# nothing of that object. The values are of no written type.
# [name, nil, run-time value, target]
SHOP = {
  "write" => { "lib/late.rb" => "module Late\n  def self.go(kind) = kind.include(Labelled)\n  def self.gone(kind) = kind.include(SupportNote)\n  def self.went(kind) = kind.include(OrderMention)\nend\n" },
  "insert" => [["app/models/concerns/labelled.rb", "  def label =", "  def seen = id?\n  def other_ids = order_ids\n"],
               ["app/services/overrides/support_note_override.rb", "  def support_note", "  def seen = message\n  def full = full_message\n"],
               ["app/mailers/order_mention.rb", "  def order_mention", "  def seen = action_name\n  def kept = headers\n"]]
}.freeze
CASES = [
  ["id?", nil, ":odd", "Labelled#seen"], ["order_ids", nil, ":odd", "Labelled#other_ids"],
  ["message", nil, ":odd", "SupportNote#seen"], ["full_message", nil, ":odd", "SupportNote#full"],
  ["action_name", nil, ":odd", "OrderMention#seen"], ["headers", nil, ":odd", "OrderMention#kept"],
].freeze
