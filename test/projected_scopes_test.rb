# frozen_string_literal: true

require "test_helper"

# Which models code of the app reads through a relation of chosen columns.
class ProjectedScopesTest < Minitest::Test
  READS = "class Order < ApplicationRecord\n  scope :paid, -> { where(status: \"paid\") }\n  scope :thin, -> { select(:status) }\n  def self.latest = order(:id).first!.id\n  def self.newer = latest\n  def self.recent = where(status: \"paid\").order(:id)\nend\n"

  def found(text, model = READS)
    Sigfactory::ProjectedScopes.found({ "app/models/order.rb" => model, "app/a.rb" => text }, Shop.facts.models, Shop.facts.models.to_h { [_1.name, Sigfactory::Signatures.scope_names(_1)] }).transform_values { File.basename(_1) }
  end

  def test_a_class_method_that_reads_a_record_in_a_relation_of_chosen_columns
    [
      "Order.select(:status).latest\n",
      "Order.select(\"status\").latest\n",
      "Order.where(id: 1).select(:status).order(:id).latest\n",
      "Order.reselect(:status).latest\n",
      "Order.from(given).latest\n",
      "Order.select(:status).newer\n",
      "Order.select(:status).paid.latest\n",
      "Order.select(:status).pending.latest\n",
      "Order.thin.latest\n",
      "Order.paid.merge(Order.select(:status)).latest\n",
      "Order.select(:status).public_send(:latest)\n",
      "customer.orders.select(:status).latest\n",
      "rows.select(:status).latest\n",
      "rows = Order.select(:status)\nrows.latest\n",
      "rows = given ? Order.select(:status) : Order.all\nrows.latest\n",
      "Order.select(:status).tap { |rows| rows.latest }\n",
      "Order.select(:status).then { _1.latest }\n",
      "Order.select(:status).then { it.latest }\n",
      "def show = @orders = Order.select(:status)\ndef last = @orders.latest\n",
      "def thin_rows = Order.select(:status)\ndef last = thin_rows.latest\n",
      "def last(rows) = rows.latest\nlast(Order.select(:status))\n",
      "def last(rows: nil) = rows.latest\nlast(rows: Order.select(:status))\n",
      "class Report\n  def initialize(rows) = @rows = rows\n  def last = @rows.latest\nend\nReport.new(Order.select(:status))\n",
      "class Report\n  attr_reader :rows\n  def initialize(rows) = @rows = rows\nend\nReport.new(Order.select(:status)).rows.latest\n",
      "def last(first, rows) = rows.latest\nlast(*given, Order.select(:status))\n",
      "def last(rows:) = rows.latest\nrows = Order.select(:status)\nlast(rows:)\n",
      "def each_rows = yield(Order.select(:status))\neach_rows { |rows| rows.latest }\n",
      "Order.select(:status).then(&:latest)\n",
      "Order.select(:status).then { |rows| rows }.latest\n",
      "Order.select(:status).in_batches { |rows| rows.latest }\n",
      "Order.select(:status).public_send(given)\n",
      "page.rows = Order.select(:status)\npage.rows.latest\nclass Page\n  attr_accessor :rows\nend\n",
      "[Order.select(:status), Order.all].each { |rows| rows.latest }\n",
      "[Order.select(:status)].first.latest\n",
      "{ rows: Order.select(:status) }.fetch(:rows).latest\n",
      "{ rows: Order.select(:status) }.each { |_, rows| rows.latest }\n",
      "rows = []\nrows, last = Order.select(:status), 1\nrows.latest\n",
      "def show(options) = options[:rows].latest\nshow(rows: Order.select(:status))\n",
      "def show(**options) = options[:rows].latest\nshow(rows: Order.select(:status))\n",
      "def show(*all) = all.each { |rows| rows.latest }\nshow(1, Order.select(:status))\n",
      "def show(rows, given = nil, last) = rows.latest\nshow(Order.select(:status), 1)\n",
      "ROWS = Order.select(:status)\nROWS.latest\n",
      "pick = -> { Order.select(:status) }\npick.call.latest\n",
      "def pick\n  return Order.select(:status) if given\n\n  nil\nend\npick.latest\n"
    ].each { |text| assert_equal({ "Order" => "a.rb" }, found(text), text) }
  end

  def test_a_record_made_in_such_a_relation_runs_its_callbacks_there
    ["Order.select(:status).scoping { given }\n", "Order.select(:status).create!(total: 1)\n", "Order.select(:status).new\n", "Order.thin.find_or_create_by(id: 1)\n"].each do |text|
      assert_equal({ "Order" => "a.rb" }, found(text), text)
    end
  end

  def test_what_reads_no_record_of_its_own_scope_is_left_alone
    [
      "Order.select(:status).recent\n",
      "Order.select(:status).paid.thin\n",
      "Order.select(:status).to_a\n",
      "class Report\n  def initialize(rows) = @rows = rows\nend\nclass Other\n  def initialize(rows) = rows.latest\nend\nReport.new(Order.select(:status))\n",
      "Order.select(:status).each { |order| order.latest }\n",
      "Order.latest\n",
      "Order.where(id: 1).latest\n",
      "Order.all.select { _1.total }.latest\n",
      "Customer.select(:name).latest\n",
      "Customer.where(id: Order.select(:customer_id))\nOrder.latest\n",
      "Order.select(:status)\nOrder.create!\n"
    ].each { |text| assert_empty found(text), text }
  end

  def test_a_class_method_that_hands_its_scope_on
    {
      "def self.latest = Report.new(all)" => true, "def self.latest = all.each { |each| each.id }" => true, "def self.latest = Order.last!" => true,
      "def self.latest = @rows = all.to_a" => true, "def self.latest\n    rows = where(id: 1)\n    rows.first\n  end" => true,
      "class << self\n    def latest = first!\n  end" => true,
      "def self.latest = exists?(status: \"paid\")" => false, "def self.latest = where.not(id: Customer.select(:id))" => false, "def self.latest = Customer.first!" => false
    }.each do |method, read|
      assert_equal read ? { "Order" => "a.rb" } : {}, found("Order.select(:status).latest\n", "class Order < ApplicationRecord\n  #{method}\nend\n"), method
    end
  end

  def test_a_class_method_of_a_module_or_of_a_class_above
    assert_equal({ "Order" => "a.rb" }, found("Order.select(:status).latest\n", "module Dated\n  class_methods do\n    def latest = first!\n  end\nend\n"))
    assert_equal({ "Order" => "a.rb" }, found("Order.select(:status).latest\n", "module Dated\n  module ClassMethods\n    def latest = first!\n  end\nend\n"))
    assert_equal({ "Order" => "a.rb" }, found("Order.select(:status).latest\n", "class ApplicationRecord\n  def self.latest = first!\nend\n"))
    assert_equal({ "GiftCoupon" => "a.rb" }, found("GiftCoupon.select(:code).latest\n", "class Coupon < ApplicationRecord\n  def self.latest = first!\nend\n"))
    assert_equal({ "Order" => "a.rb" }, found("Order.select(:status).latest\n", "module Dated\n  def latest = first!\nend\nOrder.extend(Dated)\n"))
    assert_equal({ "Order" => "a.rb" }, found("Order.select(:status).latest\n", "Order.class_eval do\n  def self.latest = first!\nend\n"))
    assert_equal({ "Order" => "a.rb" }, found("Order.select(:status).latest\n", "def Order.latest = first!\n"))
    assert_empty found("Order.select(:status).latest\n", "module Dated\n  def self.latest = first!\nend\nclass Report\n  def self.latest = first!\nend\n")
    assert_empty found("Order.select(:status).latest\n", "class Customer < ApplicationRecord\n  def self.latest = first!\nend\n")
  end
end
