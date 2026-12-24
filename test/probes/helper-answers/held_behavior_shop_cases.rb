# frozen_string_literal: true

# Code that the app does not autoload holds the helper on an object that
# answers each name itself.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\n  def line_link = link_to(\"x\", \"/y\")\n  def line_amount = amount(3)\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :amount, to: :view\n  attr_reader :view\nend\n",
    "test/helpers/order_line_helper_test.rb" => "require \"test_helper\"\n\nclass OrderLineHelperTest < ActiveSupport::TestCase\n  include ActionView::TestCase::Behavior\n  def link_to(*) = :odd\n  def amount(*) = :odd\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["held by a behavior, linked", nil, ":odd", "OrderLine#linked"],
  ["held by a behavior, counted", nil, ":odd", "OrderLine#counted"],
  ["held by a behavior, line_link", nil, ":odd", "OrderLineHelper#line_link"],
  ["held by a behavior, line_amount", nil, ":odd", "OrderLineHelper#line_amount"]
].freeze
