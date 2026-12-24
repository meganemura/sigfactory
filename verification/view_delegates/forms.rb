# name => [files, target, what runs with `view` an object of the mailer's view class]
LINE = "class OrderLine\n  def initialize(order, view:)\n    @order = order\n    @view = view\n  end\n\n  def linked = link_to(\"x\", \"/y\")\n  def built = tag\n  def reached = order_url(1)\n  def counted = amount(3)\n\n  private\n\n  delegate :link_to, :tag, :order_url, :amount, to: :view\n  attr_reader :view\nend\n"
HELP = "module OrderLineHelper\n%s  def line_of(order) = OrderLine.new(order, view: self)\nend\n"
INSERT = [["app/mailers/receipt_mailer.rb", "  helper ReceiptsHelper, MoneyHelper\n", "  helper MoneyHelper, OrderLineHelper\n"]].freeze
def f(target, run, more = {}, inside = "") = [{ "app/helpers/order_line_helper.rb" => HELP % inside, "app/models/order_line.rb" => LINE }.merge(more), "OrderLine##{target}", run]
ODD = "module Odd\n  def link_to(*) = 1\n  def tag(*) = 1\n  def order_url(*) = 1\n  def amount(*) = 1\nend\n"
DEL = "module Odd\n  delegate :link_to, :tag, :order_url, :amount, to: :rank\n  def rank = Rank.new\nend\nclass Rank\n  def link_to(*) = 1\n  def tag(*) = 1\n  def order_url(*) = 1\n  def amount(*) = 1\nend\n"
taker = ->(body, more = "") { { "app/models/plain_taker.rb" => "class PlainTaker\n#{body}end\n#{more}" } }
MISS = "  include OrderLineHelper\n  def method_missing(name, *) = 1\n  def respond_to_missing?(*) = true\n"
FORMS = {}
%w[linked built reached counted].each do |t|
  FORMS["right #{t}"] = f(t, "view.line_of(1).#{t}")
  FORMS["the module's own self #{t}"] = f(t, "OrderLineHelper.on(Thing.new).line_of(1).#{t}", { "app/models/thing.rb" => "class Thing\n  def method_missing(name, *) = 1\n  def respond_to_missing?(*) = true\nend\n" }, "  def self.on(item) = item.extend(self)\n")
  FORMS["module by its file's name #{t}"] = f(t, "PlainTaker.on(PlainTaker.new).line_of(1).#{t}", taker.("  def self.on(item) = item.extend(\"order_line_helper\".camelize.constantize)\n  def method_missing(name, *) = 1\n  def respond_to_missing?(*) = true\n"))
  FORMS["method_missing #{t}"] = f(t, "PlainTaker.new.line_of(1).#{t}", taker.(MISS))
  FORMS["struct above #{t}"] = f(t, "PlainTaker.new(->(*) { 1 }).line_of(1).#{t}", { "app/models/plain_taker.rb" => "class PlainTaker < Struct.new(:rank)\n  include OrderLineHelper\n  delegate :link_to, :tag, :order_url, :amount, to: :other\n  def other = Rank.new\nend\nclass Rank\n  def link_to(*) = 1\n  def tag(*) = 1\n  def order_url(*) = 1\n  def amount(*) = 1\nend\n" })
  FORMS["delegator #{t}"] = f(t, "PlainTaker.new(Rank.new).line_of(1).#{t}", { "app/models/plain_taker.rb" => "class PlainTaker < SimpleDelegator\n  include OrderLineHelper\nend\nclass Rank\n  def link_to(*) = 1\n  def tag(*) = 1\n  def order_url(*) = 1\n  def amount(*) = 1\nend\n" })
  FORMS["late delegates on the view #{t}"] = f(t, "view.odd_line(1).#{t}", { "app/models/odd.rb" => DEL }, "  def odd_line(order)\n    extend Odd\n    line_of(order)\n  end\n")
  FORMS["helper by a symbol late #{t}"] = f(t, "PlainMailer.open; PlainMailer.new.view_context.line_of(1).#{t}", { "app/mailers/plain_mailer.rb" => "class PlainMailer < ActionMailer::Base\n  helper_method :link_to, :tag, :order_url, :amount\n  def self.open = helper(:order_line)\n  private\n  delegate :link_to, :tag, :order_url, :amount, to: :rank\n  def rank = Rank.new\nend\nclass Rank\n  def link_to(*) = 1\n  def tag(*) = 1\n  def order_url(*) = 1\n  def amount(*) = 1\nend\n" })
  FORMS["helper methods late #{t}"] = f(t, "PlainMailer.open; PlainMailer.new.view_context.line_of(1).#{t}", { "app/mailers/plain_mailer.rb" => "class PlainMailer < ActionMailer::Base\n  helper OrderLineHelper, MoneyHelper\n  def self.open = helper_method(:link_to, :tag, :order_url, :amount)\n  private\n  delegate :link_to, :tag, :order_url, :amount, to: :rank\n  def rank = Rank.new\nend\nclass Rank\n  def link_to(*) = 1\n  def tag(*) = 1\n  def order_url(*) = 1\n  def amount(*) = 1\nend\n" })
  FORMS["the helper's own test #{t}"] = f(t, "nil", { "test/order_line_helper_test.rb" => "require \"test_helper\"\nclass OrderLineHelperTest < ActionView::TestCase\n  include MoneyHelper\n  delegate :link_to, :tag, :order_url, :amount, to: :rank\n  def rank = Class.new(BasicObject) { def method_missing(*) = 1 }.new\n  test(\"x\") { assert_equal 1, line_of(1).#{t} }\nend\n" })
end
FORMS["a direct route, full_url_for"] = f("reached", "view.line_of(1).reached", { "config/routes.rb" => "Rails.application.routes.draw do\n  resources :orders, only: :show\n  direct(:home) { \"/\" }\nend\n", "app/models/order_line.rb" => LINE.sub("order_url(1)", "home_url").sub(":order_url,", ":home_url,"), "app/helpers/money_helper.rb" => "module MoneyHelper\n  def amount(cents) = format(\"%d cents\", cents)\n  def full_url_for(*) = 1\nend\n" })
FORMS["a view's own options"] = f("reached", "view.line_of(1).reached", { "app/helpers/money_helper.rb" => "module MoneyHelper\n  def amount(cents) = format(\"%d cents\", cents)\n  def url_for(*) = 1\nend\n" })
FORMS["a delegate with a block"] = f("linked", "view.line_of(1).linked", { "app/models/order_line.rb" => LINE.sub("link_to(\"x\", \"/y\")", "link_to(\"/y\") { 1 }") })
FORMS["tag with arguments"] = f("built", "view.line_of(1).built", { "app/models/order_line.rb" => LINE.sub("built = tag", "built = tag(*[\"br\"])") })
FORMS["tag with a hash"] = f("built", "view.line_of(1).built", { "app/models/order_line.rb" => LINE.sub("built = tag", "built = tag(**{ name: \"br\" })") })
# The same calls written in the helper itself, whose types no delegate gives.
OWN = "  def plain_linked = link_to(\"x\", \"/y\")\n  def plain_reached = order_url(1)\n  def plain_counted = amount(3)\n  def plain_home = home_url\n"
{ "helper by a symbol late" => %w[counted], "helper methods late" => %w[linked counted], "the helper's own test" => %w[linked reached] }.each do |form, targets|
  targets.each do |t|
    files, = FORMS.fetch("#{form} #{t}")
    FORMS["in the helper, #{form} #{t}"] = [files.merge("app/helpers/order_line_helper.rb" => HELP % OWN.sub(/^.*home.*\n/, "")), "OrderLineHelper#plain_#{t}", FORMS.fetch("#{form} #{t}")[2].sub("line_of(1).", "plain_")]
  end
end
FORMS["in the helper, a direct route"] = [FORMS.fetch("a direct route, full_url_for").first.merge("app/helpers/order_line_helper.rb" => HELP % OWN), "OrderLineHelper#plain_home", "view.plain_home"]
%w[linked reached counted].each { |t| FORMS["in the helper, right #{t}"] = f(t, "view.plain_#{t}", {}, OWN.sub(/^.*home.*\n/, "")).tap { _1[1] = "OrderLineHelper#plain_#{t}" } }
