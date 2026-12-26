# frozen_string_literal: true

# A module that views mix in after the boot answers each name ahead.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/helpers/order_line_helper.rb" => "module OrderLineHelper\n  def line_of(order) = OrderLine.new(order, view: self).linked\nend\n",
    "app/models/order_line.rb" => "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def spelled = tag.br\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n",
    "app/models/plain_taker.rb" => "class PlainTaker\n  def self.lend = ActionView::Base.include(Module.new { def link_to(*) = :odd; def tag(*) = :odd; def order_url(*) = :odd; def amount(*) = :odd })\nend\n"
  },
  "insert" => [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]]
}.freeze
CASES = [
  ["VD late_include linked", nil, ":odd", "OrderLine#linked"],
  ["VD late_include link_to", nil, ":odd", "OrderLine#link_to"],
  ["VD late_include built", nil, ":odd", "OrderLine#built"],
  ["VD late_include spelled", nil, ":odd", "OrderLine#spelled"],
  ["VD late_include reached", nil, ":odd", "OrderLine#reached"],
  ["VD late_include counted", nil, ":odd", "OrderLine#counted"]
].freeze
