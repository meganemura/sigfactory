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

  def test_a_class_method_that_runs_other_code_which_reads_the_model
    asked = "Order.select(:status).latest\n"
    {
      "Report.new.last" => "class Report\n  def last = Order.first!\nend\n",
      "Report.new.last(1) " => "class Report\n  def last(_) = other\n  def other = Halfway.last\nend\nclass Halfway\n  def self.last = Order.last!\nend\n",
      "Report.new" => "class Report\n  def initialize = @last = Order.first!\nend\n",
      "new.above" => "class Order\n  def above = self.class.first!\nend\n",
      "helper.last" => "class Report\n  def last = MODEL.first\n  MODEL = Order\nend\n",
      "helper.again" => "class Report\n  def again = given ? again : last\n  def last = Order.first!\nend\n"
    }.each do |body, others|
      assert_equal({ "Order" => "a.rb" }, found(asked + others, "class Order < ApplicationRecord\n  def self.latest = #{body}\nend\n"), body)
    end
    assert_empty found("#{asked}class Report\n  def last = Customer.first!\nend\n", "class Order < ApplicationRecord\n  def self.latest = Report.new.last\nend\n")
  end

  # Two methods that call each other read what either of them reads, in
  # whichever order they are asked for.
  def test_methods_that_call_each_other
    model = "class Order < ApplicationRecord\n  def self.one = given ? two : first!\n  def self.two = given ? one : 1\nend\n"
    ["Order.select(:status).one\nOrder.select(:status).two\n", "Order.select(:status).two\n"].each do |text|
      assert_equal({ "Order" => "a.rb" }, found(text, model), text)
    end
  end

  def test_a_block_that_a_class_method_runs
    { "def self.within = yield" => true, "def self.within(&run) = run.call" => true, "def self.within = 1" => false }.each do |method, read|
      assert_equal read ? { "Order" => "a.rb" } : {}, found("Order.select(:status).within { Report.last }\n", "class Order < ApplicationRecord\n  #{method}\nend\n"), method
    end
  end

  def test_a_scope_that_is_no_lambda_literal
    ["proc { select(:status) }", "lambda { select(:status) }", "Proc.new { select(:status) }", "Thin", "Thin.new(:status)"].each do |body|
      assert_equal({ "Order" => "a.rb" }, found("Order.thin.latest\n", "class Order < ApplicationRecord\n  scope :thin, #{body}\n  def self.latest = first!\nend\n# select\n"), body)
    end
    assert_empty found("Order.thin.latest\n", "class Order < ApplicationRecord\n  scope :thin, proc { where(id: 1) }\n  def self.latest = first!\nend\n# select\n")
  end

  # Every column, and values beside them: a whole record.
  def test_columns_beside_every_one_of_the_model
    [
      "scope :voted, -> { select(arel_table[Arel.star], Vote.arel.as(\"vote\")) }",
      "scope :voted, -> { select(\"orders.*\") }",
      "scope :voted, -> { select(\"orders.*\", Vote.arel.as(\"vote\")) }",
      "def self.voted = select(self.arel_table[Arel.star])"
    ].each { |scope| assert_empty(found("Order.voted.latest\n", READS.sub("end\n", "  #{scope}\nend\n")), scope) }
    assert_empty found("Order.select(\"orders.*\").latest\n")
    [
      "scope :voted, -> { select(arel_table[Arel.star], Vote.arel.as(\"status\")) }",
      "scope :voted, -> { select(arel_table[Arel.star], Vote.arel.as(\"id\")) }",
      "scope :voted, -> { select(arel_table[Arel.star], Vote.arel.as(name)) }",
      "scope :voted, -> { select(arel_table[Arel.star], Vote.arel.as(\"vote, 1 AS status\")) }",
      "scope :voted, -> { select(arel_table[Arel.star], Arel.sql(\"1 AS status, 2\").as(\"vote\")) }",
      "scope :voted, -> { select(arel_table[Arel.star], :status) }",
      "scope :voted, -> { select(\"customers.*\") }",
      "scope :voted, -> { select(\"*\") }",
      "scope :voted, -> { select(Customer.arel_table[Arel.star]) }",
      "scope :voted, -> { from(\"orders.*\") }",
      "def self.arel_table = Customer.arel_table\n  scope :voted, -> { select(arel_table[Arel.star]) }"
    ].each { |scope| assert_equal({ "Order" => "a.rb" }, found("Order.voted.latest\n", READS.sub("end\n", "  #{scope}\nend\n")), scope) }
    ["Order.select(:status).select(\"orders.*\").latest\n", "Customer.first.orders.select(\"customers.*\").latest\n", "Order.select(\"customers.*\").latest\n"].each { |text| assert_equal({ "Order" => "a.rb" }, found(text), text) }
  end

  # A call on the class in its own scope reaches no other object's method.
  def test_a_call_that_reaches_no_method_of_another_object
    other = "class Page\n  def all = Order.first!\n  def self.[](name) = Order.first!\n  def as(name) = Order.first!\nend\n"
    ["scope :mine, -> { all }", "scope :mine, -> { where(arel_table[:id].as(\"n\")) }", "def self.mine = all"].each do |scope|
      assert_empty(found("Order.select(:status).mine\n#{other}", READS.sub("end\n", "  #{scope}\nend\n")), scope)
    end
    [
      ["scope :mine, -> { tap { all } }", other],
      ["scope :mine, -> { all }", "module Page\n  def all = Order.first!\nend\n"],
      ["scope :mine, -> { all }", "class ActiveRecord::Relation\n  def all = Order.first!\nend\n"],
      ["scope :mine, -> { all }", "def all = Order.first!\n"],
      ["scope :mine, -> { where(arel_table[:id].as(\"n\")) }", "module Page\n  def as(name) = Order.first!\nend\n"],
      ["scope :mine, -> { where(arel_table[:id].as(\"n\")) }", "class Arel::Attributes::Attribute\n  def as(name) = Order.first!\nend\n"],
      ["scope :mine, -> { where(arel_table[:id].tap { |id| id.as(\"n\") }) }", other]
    ].each { |scope, text| assert_equal({ "Order" => "a.rb" }, found("Order.select(:status).mine\n#{text}", READS.sub("end\n", "  #{scope}\nend\n")), [scope, text].join("\n")) }
  end
end
