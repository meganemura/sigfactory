# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/nil_stops"

# Which parameters show their nil to no code. Each form is a job of one
# class, and a run of it with nil says whether some code saw the nil.
class NilStopsTest < Minitest::Test
  NIL = %w[nil? to_s to_a inspect == ! is_a? respond_to? send tap then & present? blank?].freeze

  def stops?(body, others = {}, name: "perform", related: { "::PackJob" => [], "::Shop" => [] })
    texts = { "job.rb" => "class PackJob\n#{body}\nend\n" }.merge(others)
    Sigfactory::NilStops.new(texts, Sigfactory::Redefined.definitions(texts), related, above: ->(name) { name == "ActiveModel::Errors" }, hides: -> { !NIL.include?(_1) }, from: Set.new) { !(NIL + ["items"]).include?(_1) }.stops?("::PackJob", name, "order")
  end

  def test_a_call_that_raises
    assert stops?("def perform(order) = order.pack")
    assert stops?("def perform(order) = order[:weight]")
    assert stops?("def perform(order:, late: false) = late ? order.pack : order.hold")
    refute stops?("def perform(order) = order.nil?")
    refute stops?("def perform(order) = order&.pack")
    refute stops?("def perform(order) = order")
    refute stops?("def perform(order) = defined?(order.pack)")
    refute stops?("def perform(order) = \"\#{order}\"")
    refute stops?("def perform(order) = order ? order.pack : 0")
  end

  # `items` is a name that a test gives one object with a def of its own.
  def test_a_call_that_a_test_answers
    assert stops?("def perform(order) = order.items")
    assert stops?("def perform(order)\nitems = order.items\norder.pack\nShop.log(order, items)\nend")
    refute stops?("def perform(order)\nitems = order.items\nShop.log(order, items)\nend")
  end

  def test_what_comes_behind_such_a_call
    assert stops?("def perform(order)\nweight = order.weight\nShop.log(order, weight)\nend")
    assert stops?("def perform(order)\nreturn if order.gone?\nitems.each { Shop.log(order) }\nend")
    assert stops?("def perform(order)\nif Shop.open?\norder.pack\nShop.log(order)\nend\nend")
    assert stops?("def perform(order)\n@weight = [Shop.tare, (order.weight || 0)]\n@order = order\nend")
    refute stops?("def perform(order)\nShop.log(order)\norder.pack\nend")
    refute stops?("def perform(order)\norder.pack if Shop.open?\nShop.log(order)\nend")
    refute stops?("def perform(order)\nitems.each { order.pack }\nShop.log(order)\nend")
    refute stops?("def perform(order)\nShop.open? && order.pack\nShop.log(order)\nend")
    refute stops?("def perform(order)\nShop&.add(order.weight)\nShop.log(order)\nend")
    refute stops?("def perform(order)\nbegin\norder.pack\nrescue NoMethodError\n0\nend\nShop.log(order)\nend")
    refute stops?("def perform(order)\norder.pack\nrescue NoMethodError\nShop.log(order)\nend")
    refute stops?("def perform(order)\norder.pack\nensure\nShop.log(order)\nend")
  end

  def test_a_method_that_takes_it
    skip_it = "private def skip?(order) = order.held?"
    assert stops?("def perform(order)\nreturn if !late && skip?(order)\norder.pack\nend\n#{skip_it}")
    assert stops?("def perform(order) = ship(1, to: order)\ndef ship(count, to:) = to.pack(count)")
    assert stops?("def perform(order) = ship(order:)\ndef ship(order:) = order.pack")
    assert stops?("def perform(order) = one(order)\ndef one(order, n = 1) = n > 3 ? order.pack : two(order)\ndef two(item) = one(item, 9)")
    refute stops?("def perform(order) = skip?(order)\ndef skip?(order) = order.nil?")
    refute stops?("def perform(order) = skip?(order)"), "no def in sight"
    refute stops?("def perform(order) = Shop.skip?(order)\n#{skip_it}")
    refute stops?("def perform(order) = skip?(*order)\n#{skip_it}")
    refute stops?("def perform(order) = skip?([order])\n#{skip_it}")
    refute stops?("def perform(order) = skip?(order)\ndef skip?(*orders) = orders.first.held?")
    refute stops?("def perform(order) = skip?(order)\ndef skip?((order, _)) = order.held?")
    refute stops?("def perform(order) = skip?(order: order)\ndef skip?(options) = options.held?")
    refute stops?("def perform(order) = Shop.run { skip?(order) }\n#{skip_it}"), "a block may run on another object"
    refute stops?("def perform(order, last = order) = order.pack")
  end

  # The test is in the text of the caller, where a check reads it.
  def test_a_call_behind_a_test_of_the_variable
    tested = lambda do |body|
      text = "class Desk\ndef run\n#{body}\nend\nend"
      Sigfactory::NilStops.new({ "desk.rb" => text }, [], {}, above: ->(_) { false }, hides: ->(_) { true }, from: Set.new) { true }.tested?("desk.rb", 3, "pack")
    end
    assert tested.("halt if @order && !Shop.pack(@order)")
    assert tested.("@order ? Shop.pack(@order) : nil")
    assert tested.("Shop.pack(@order) unless @order.nil?")
    assert tested.("@order && Shop.late? && Shop.pack(order: @order)")
    assert tested.("@order && @box && Shop.pack(@order, @box)")
    refute tested.("@order && Shop.pack(@order, @box)")
    refute tested.("@order || Shop.pack(@order)")
    refute tested.("Shop.pack(@order)")
    refute tested.("@box && Shop.pack(@order)")
    refute tested.("@order && Shop.each { Shop.pack(@order) }"), "a block may run later"
    refute tested.("@order && Shop.pack(@order); Shop.pack(@order)")
    refute tested.("@order && Shop.hold(@order)"), "another call"
  end

  def test_another_method_of_the_name
    job = "def perform(order) = skip?(order)\ndef skip?(order) = order.held?"
    assert stops?(job, { "shop.rb" => "class Shop\ndef skip?(order) = order.nil?\nend" })
    assert stops?(job, { "test.rb" => "class PackJobTest\ndef test_it\ndef @job.skip?(*)\ntrue\nend\nend\nend" })
    assert stops?(job, { "errors.rb" => "ActiveModel::Errors.prepend(Skips)" })
    refute stops?(job, { "errors.rb" => "ActiveModel::Error.prepend(Skips)" }), "a name no signature knows"
    refute stops?(job, { "test.rb" => "class PackJobTest\ndef test_it\ndef @job.skip?(*) = Shop.log(*)\nend\nend" })
    refute stops?(job, { "test.rb" => "class PackJobTest\ndef test_it\ndef @job.skip?(order) = order.nil?\nend\nend" })
    refute stops?(job, { "test.rb" => "class PackJobTest\ndef test_it\ndef @job.skip?(*)\nsuper\nend\nend\nend" })
    refute stops?(job, { "shop.rb" => "module Skips\ndef skip?(order) = order.nil?\nend" })
    refute stops?(job, { "shop.rb" => "class LateJob < PackJob\ndef skip?(order) = order.nil?\nend" }, related: { "::PackJob" => ["::LateJob"], "::LateJob" => ["::PackJob"] })
    refute stops?(job, { "shop.rb" => "PackJob.class_eval do\ndef skip?(order) = order.nil?\nend" })
    refute stops?(job, { "shop.rb" => "PackJob.define_method(:skip?) { |order| order.nil? }" })
    refute stops?(job, { "shop.rb" => "PackJob.prepend(Module.new { def skip?(order) = order.nil? })" })
    refute stops?("def perform(order) = skip?(order)\nattr_reader :skip?\ndef skip?(order) = order.held?")
  end

  def test_the_methods_own_def
    assert stops?("def perform(order) = order.pack", { "shop.rb" => "class Shop\ndef perform(order) = order\nend" })
    assert stops?("def perform(order) = order.pack", { "test.rb" => "def @job.perform(*) = 1" })
    refute stops?("def perform(order) = order.pack\ndef perform(order) = order")
    refute stops?("def perform(order) = order.pack", { "shop.rb" => "PackJob.class_eval do\ndef perform(item) = item\nend" })
    refute stops?("define_method(:perform) { |order| order.pack }")
  end

  def test_a_value_that_comes_back
    refute stops?("def perform(order)\norder.pack if Shop.open?\norder = nil\norder.pack\nend")
    refute stops?("def perform(order)\norder ||= Shop.last\norder.pack\nend")
    refute stops?("def perform(order)\nsuper\norder.pack\nend")
    assert stops?("def perform(order)\nsuper()\norder.pack\nend")
  end

  def test_a_class_method
    assert stops?("def self.pack(order) = weigh(order)\ndef self.weigh(order) = order.weight", name: "self.pack")
    assert stops?("def self.pack(order) = weigh(order)\ndef self.weigh(order) = order.weight\ndef weigh(order) = order", name: "self.pack")
    refute stops?("def self.pack(order) = weigh(order)\ndef self.weigh(order) = order.weight", { "shop.rb" => "module Weighs\ndef weigh(order) = order\nend" }, name: "self.pack")
    refute stops?("def self.pack(order) = weigh(order)\ndef weigh(order) = order.weight", name: "self.pack")
  end

  # What a run sees: each body that the rule clears ends in a NoMethodError
  # for nil, and hands the nil to no other object.
  def test_against_runs
    calls = ["order.pack", "skip?(order)", "Shop.log(order)", "order&.pack", "keep(order)", "(order.held? || late)"]
    frames = ["%s\n%s", "if late\n%s\nend\n%s", "[1].each { %s }\n%s", "return if %s\n%s", "x = (late && %s)\n%s", "begin\n%s\nrescue ArgumentError\n1\nend\n%s"]
    cleared = 0
    frames.product(calls, calls) do |frame, one, other|
      body = "def perform(order, late = false)\n#{format(frame, one, other)}\nend\ndef skip?(order) = order.held?\ndef keep(order) = @kept = order"
      next unless stops?(body)

      cleared += 1
      [true, false].each do |late|
        saw = []
        shop = Object.new
        shop.define_singleton_method(:log) { saw << _1 }
        job = Class.new { const_set(:Shop, shop) }
        job.class_eval(body.gsub("Shop.", "self.class::Shop."))
        one = job.new
        begin
          one.perform(nil, late)
        rescue NoMethodError
          nil
        end
        assert_empty saw, body
        refute one.instance_variable_defined?(:@kept), body
      end
    end
    assert_operator cleared, :>, 20
  end
end
