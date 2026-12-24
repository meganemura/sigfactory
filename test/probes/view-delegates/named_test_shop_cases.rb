# frozen_string_literal: true

# The test of the helper answers each name itself, and Rails mixes the helper into it.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n",
    "test/helpers/order_line_helper_test.rb" => "class OrderLineHelperTest < ActionView::TestCase\n  def link_to(*) = :odd\n  def tag(*) = :odd\n  def order_url(*) = :odd\n  def amount(*) = :odd\n  test(\"x\") { assert line_of(1) }\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD named_test linked", nil, ":odd", "OrderLine#linked"],
  ["VD named_test link_to", nil, ":odd", "OrderLine#link_to"],
  ["VD named_test built", nil, ":odd", "OrderLine#built"],
  ["VD named_test spelled", nil, ":odd", "OrderLine#spelled"],
  ["VD named_test reached", nil, ":odd", "OrderLine#reached"],
  ["VD named_test counted", nil, ":odd", "OrderLine#counted"]
].freeze
