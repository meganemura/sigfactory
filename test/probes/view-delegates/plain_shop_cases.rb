# frozen_string_literal: true

# A class that a helper hands itself to delegates to the view: each keeps
# the type of what the view answers.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD control linked", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "OrderLine#linked"],
  ["VD control link_to", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "OrderLine#link_to"],
  ["VD control built", nil, "module ActionView; module Helpers; module TagHelper; class TagBuilder; end; end; end; end; ActionView::Helpers::TagHelper::TagBuilder.new", "OrderLine#built"],
  ["VD control spelled", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "OrderLine#spelled"],
  ["VD control reached", nil, "\"/orders/1\"", "OrderLine#reached"],
  # A helper of the app's own has no answer: see late_helper_shop_cases.rb and late_helper_method_shop_cases.rb.
  ["VD own helper counted", nil, "\"3 cents\"", "OrderLine#counted"]
].freeze
