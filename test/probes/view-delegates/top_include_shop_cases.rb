# frozen_string_literal: true

# Every object holds the helper after an include at the top of a file.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n",
    "lib/tasks/plain_taker.rake" => "include OrderLineHelper\nclass PlainTaker\n  def link_to(*) = :odd\n  def tag(*) = :odd\n  def order_url(*) = :odd\n  def amount(*) = :odd\nend\ntask(:x) { PlainTaker.new.line_of(1) }\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD top_include linked", nil, ":odd", "OrderLine#linked"],
  ["VD top_include link_to", nil, ":odd", "OrderLine#link_to"],
  ["VD top_include built", nil, ":odd", "OrderLine#built"],
  ["VD top_include spelled", nil, ":odd", "OrderLine#spelled"],
  ["VD top_include reached", nil, ":odd", "OrderLine#reached"],
  ["VD top_include counted", nil, ":odd", "OrderLine#counted"]
].freeze
