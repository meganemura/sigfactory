# frozen_string_literal: true

# A def on the one view that is handed on answers each name ahead.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n",
    "app/models/plain_taker.rb" => "class PlainTaker\n  def self.lend(view)\n    def view.link_to(*) = :odd\n    def view.tag(*) = :odd\n    def view.order_url(*) = :odd\n    def view.amount(*) = :odd\n    view\n  end\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD on_object linked", nil, ":odd", "OrderLine#linked"],
  ["VD on_object link_to", nil, ":odd", "OrderLine#link_to"],
  ["VD on_object built", nil, ":odd", "OrderLine#built"],
  ["VD on_object spelled", nil, ":odd", "OrderLine#spelled"],
  ["VD on_object reached", nil, ":odd", "OrderLine#reached"],
  ["VD on_object counted", nil, ":odd", "OrderLine#counted"]
].freeze
