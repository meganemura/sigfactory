# frozen_string_literal: true

require "test_helper"

# Which parameters a body surely hands to the writer of a belongs_to, which
# raises for a value of another class: the calls that reach it, and the code
# of the app that may stand in the way.
class AssociationWritesTest < Minitest::Test
  MODELS = { "::Order" => { "customer" => "::Customer", "coupon" => "::Coupon" }, "::Customer" => {} }.freeze
  COLUMNS = { "::Order" => Set["label", "customer_id"] }.freeze

  # What each place of the first call takes, where the app also holds the
  # other texts.
  def places(call, reached, *texts, modules: [])
    definitions = Sigfactory::Redefined.definitions(texts.each_with_index.to_h { |text, index| ["app/#{index}.rb", text] })
    related = ->(name) { name == "::Order" ? ["::Order", "::ApplicationRecord", "::RushOrder", "::Countable"] : [name] }
    writes = Sigfactory::AssociationWrites.new(MODELS, COLUMNS, related, definitions, modules)
    writes.of(Prism.parse(call).value.statements.body.fetch(0), Array(reached))
  end

  def test_a_method_that_a_text_gives_one_object
    names = ->(text) { Sigfactory::AssociationWrites.on_objects(text) }
    ["after_find { def self.tag = 1 }", "OPEN = -> { def self.tag = 1 }", "def open\n  def self.tag = 1\nend", "def open\n  class << self\n    def tag = 1\n  end\nend", "def order.tag = 1", "class << order\n  def tag = 1\nend"].each do |body|
      assert_equal ["tag"], names.("class Order\n#{body}\nend\n"), body
    end
    ["after_find { define_singleton_method(:tag) { 1 } }", "def open = define_singleton_method(\"tag\") { 1 }", "order.define_singleton_method(:tag) { 1 }", "after_find { send(:define_singleton_method, :tag) { 1 } }"].each { |body| assert_equal ["tag"], names.("class Order\n#{body}\nend\n"), body }
    ["after_find { define_singleton_method(name) { 1 } }", "MAKE = method(:define_singleton_method)"].each { |body| assert_equal [nil], names.("class Order\n#{body}\nend\n"), body }
    ["define_singleton_method(:tag) { 1 }", "Order.define_singleton_method(:tag) { 1 }"].each { |body| assert_equal [], names.("class Order\n#{body}\nend\n"), body }
    ["def tag = 1", "def self.tag = 1", "class << self\n  def tag = 1\nend", "def Order.tag = 1", "after_find { def tag = 1 }"].each { |body| assert_equal [], names.("class Order\n#{body}\nend\n"), body }
  end

  CUSTOMER = { "customer" => ["::Customer", true] }.freeze

  def test_each_call_that_hands_a_keyword_to_the_writer
    assert_equal({ 0 => ["::Customer", true] }, places("order.customer = value", "::Order#customer="))
    assert_equal CUSTOMER, places("Order.new(customer: value)", "::Order#initialize")
    assert_equal CUSTOMER, places("Order.create(customer: value)", "::Order.create")
    assert_equal CUSTOMER, places("Order.create!(customer: value)", "::Order.create!")
    assert_equal CUSTOMER, places("order.assign_attributes(customer: value)", "::Order#assign_attributes")
    assert_equal CUSTOMER, places("order.update(customer: value)", "::Order#update")
    assert_equal CUSTOMER, places("order.update!(customer: value)", "::Order#update!")
    assert_equal({ "customer" => ["::Customer", true], "coupon" => ["::Coupon", true] }, places("Order.new(label: 1, customer: a, coupon: b)", "::Order#initialize"))
  end

  def test_a_call_that_may_reach_something_else_says_nothing
    assert_empty places("Order.where(customer: value)", "::Order.where")
    assert_empty places("Order.create!(customer: value)", [])
    assert_empty places("Order.create!(customer: value)", ["::Order.create!", "::Customer.create!"])
    assert_empty places("Order.create!(customer: value)", "::ActiveRecord::Relation#create!")
    assert_empty places("Order.create!({ customer: value })", "::Order.create!")
    assert_empty places("Order.create!(rows, customer: value)", "::Order.create!")
    assert_empty places("Order.create!(\"customer\" => value)", "::Order.create!")
    assert_empty places("Order.create!(label: value)", "::Order.create!")
    assert_empty places("order.customer(value)", "::Order#customer=")
  end

  def test_a_name_with_a_writer_that_the_text_does_not_know_may_end_the_run_first
    assert_equal({ "customer" => ["::Customer", false] }, places("Order.new(note: 1, customer: value)", "::Order#initialize"))
    assert_equal({ "customer" => ["::Customer", false] }, places("Order.new(**row, customer: value)", "::Order#initialize"))
    assert_equal CUSTOMER, places("Order.new(customer: value, **row)", "::Order#initialize")
  end

  # Each of these may put another method in the place of Active Record's.
  OWN = [
    "class Order; def customer=(value); super(value.to_model); end; end",
    "class ApplicationRecord; def customer=(value); end; end",
    "class RushOrder < Order; def customer=(value); end; end",
    "module Countable; def customer=(value); end; end",
    "class Order; attr_writer :customer; end",
    "class Order; define_method(name) { |value| nil }; end",
    "class Order; def assign_attributes(row) = nil; end",
    "class Order; def initialize(row) = nil; end",
    "class Order; def _assign_attribute(name, value) = nil; end",
    "class Order; def self.new(row) = allocate; end",
    "class Order; class << self; def new(row) = allocate; end; end",
    "class Order; def self.create!(row) = nil; end",
    "Order.class_eval { def customer=(value); end }",
    "record.define_singleton_method(:customer=) { |value| nil }"
  ].freeze

  def test_a_method_of_the_app_in_the_place_of_active_records_says_nothing
    OWN.each { |text| assert_empty Prism.parse(text).errors, text }
    OWN.each { |text| assert_empty places("Order.create!(customer: value)", "::Order.create!", text), text }
    assert_empty places("Order.create!(customer: value)", "::Order.create!", "module Late; def customer=(value); end; end", modules: ["Late"])
  end

  def test_another_class_may_have_a_method_of_the_name
    ["class Card; def customer=(value); end; end", "class Card; def initialize(row) = nil; end", "class Order; def coupon=(value); end; end",
     "class Card; def self.create!(row) = nil; end", "class Order; def self.update!(row) = nil; end"].each do |text|
      assert_equal CUSTOMER, places("Order.create!(customer: value)", "::Order.create!", text), text
    end
  end

  def test_an_object_with_none_of_rubys_methods
    ["class Row < BasicObject; end", "class Row; undef is_a?; end", "Row.undef_method(:is_a?)", "class Row; undef :is_a?\nend"].each { assert_match Sigfactory::AssociationWrites::BARE, _1 }
    ["text.encode(\"UTF-8\", undef: :replace)", "undefined = 1"].each { refute_match Sigfactory::AssociationWrites::BARE, _1 }
  end

  def test_a_text_that_names_a_class_whose_objects_pass_for_others
    held = ["ActiveSupport::Deprecation::DeprecatedObjectProxy", "ActiveSupport::Duration", "Jbuilder"]
    named = ->(text) { Sigfactory::AssociationWrites.stood_in?({ "app/models/row.rb" => text }, held) }
    ["ActiveSupport::Deprecation::DeprecatedObjectProxy.new(row, \"old\")", "include ActiveSupport\nDuration.new(1)", "Jbuilder.new", "Minitest::Mock.new", "class Row < BasicObject; end"].each { assert named.(_1), _1 }
    ["ActiveSupport::Concern", "Row::Duration", "Deprecation.new(DeprecatedRow)", "JbuilderRow.new"].each { refute named.(_1), _1 }
  end

  # Whether a caller surely passes a value of another class: only the app's
  # own classes, whose superclasses are all known, and Ruby's own literals.
  def test_which_values_may_be_of_the_class
    writer = Sigfactory::Signatures::Writer.new(Shop.facts, Shop.declarations, Shop.outlines, [])
    may = ->(type, name) { writer.may_be?(type, name) }
    ["::Coupon", "::GiftCoupon", "::Coupon & ::Coupon::_Unsaved", "::ApplicationRecord", "::ActiveRecord::Base", "::Object", "untyped", "::OrderListing", "::Array[untyped]"].each { assert may.(_1, "::Coupon"), _1 }
    ["::Order", "::Order & ::Order::_Unsaved", "::String", "\"a\"", ":a", "7", "nil", "true"].each { refute may.(_1, "::Coupon"), _1 }
    assert may.("::Coupon", "::GiftCoupon")

    assert_equal [true, true, true, false], %w[email email= orders shoe_size].map { writer.shows?("::Customer", _1) }
  end
end
