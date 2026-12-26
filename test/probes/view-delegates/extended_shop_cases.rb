# frozen_string_literal: true

# An object that no class statement shows holds the helper.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n",
    "app/models/plain_taker.rb" => "class PlainTaker\n  def self.lend(item) = item.extend(OrderLineHelper)\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD extended linked", nil, ":odd", "OrderLine#linked"],
  ["VD extended link_to", nil, ":odd", "OrderLine#link_to"],
  ["VD extended built", nil, ":odd", "OrderLine#built"],
  ["VD extended spelled", nil, ":odd", "OrderLine#spelled"],
  ["VD extended reached", nil, ":odd", "OrderLine#reached"],
  ["VD extended counted", nil, ":odd", "OrderLine#counted"]
].freeze
