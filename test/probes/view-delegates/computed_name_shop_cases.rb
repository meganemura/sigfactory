# frozen_string_literal: true

# The helper's name is put together.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n",
    "app/models/plain_taker.rb" => "class PlainTaker\n  include [\"Order\", \"Line\", \"Helper\"].join.constantize\n  def link_to(*) = :odd\n  def tag(*) = :odd\n  def order_url(*) = :odd\n  def amount(*) = :odd\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD computed_name linked", nil, ":odd", "OrderLine#linked"],
  ["VD computed_name link_to", nil, ":odd", "OrderLine#link_to"],
  ["VD computed_name built", nil, ":odd", "OrderLine#built"],
  ["VD computed_name spelled", nil, ":odd", "OrderLine#spelled"],
  ["VD computed_name reached", nil, ":odd", "OrderLine#reached"],
  ["VD computed_name counted", nil, ":odd", "OrderLine#counted"]
].freeze
