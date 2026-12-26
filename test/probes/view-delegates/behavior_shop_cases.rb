# frozen_string_literal: true

# Rails mixes the helper into a test by the name of its class, and no text says so.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n",
    "test/helpers/order_line_helper_test.rb" => "class OrderLineHelperTest < ActiveSupport::TestCase\n  include ActionView::TestCase::Behavior\n  def link_to(*) = :odd\n  def tag(*) = :odd\n  def order_url(*) = :odd\n  def amount(*) = :odd\n  test(\"x\") { assert line_of(1) }\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD behavior linked", nil, ":odd", "OrderLine#linked"],
  ["VD behavior link_to", nil, ":odd", "OrderLine#link_to"],
  ["VD behavior built", nil, ":odd", "OrderLine#built"],
  ["VD behavior spelled", nil, ":odd", "OrderLine#spelled"],
  ["VD behavior reached", nil, ":odd", "OrderLine#reached"],
  ["VD behavior counted", nil, ":odd", "OrderLine#counted"]
].freeze
