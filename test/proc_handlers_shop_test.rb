# frozen_string_literal: true

require "test_helper"

# `reject_if: proc { }` in a model, beside a booted copy of the shop: a value
# under that key may be the name of a method, and a Proc is none.
class ProcHandlersShopTest < Minitest::Test
  GREETS = "module GreetsHelper\n  def greeting = tidy(\"Dear\", 1)\n\n  private\n\n  def tidy(word, size) = word * size\nend\n"
  BASKET = "app/models/basket.rb"

  def basket(more = "") = "class Basket < ApplicationRecord\n  self.table_name = \"customers\"\n  has_many :orders, foreign_key: :customer_id\n#{more}  accepts_nested_attributes_for :orders, reject_if: proc { |row| row[\"note\"].blank? }\nend\n"

  def test_a_proc_is_no_name
    Shop.require!(self)
    Dir.mktmpdir do |top|
      dir = File.join(top, "shop")
      FileUtils.mkdir_p(dir)
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "app/helpers/greets_helper.rb", GREETS)
      Probe.write(dir, BASKET, basket)
      # A method that the objects of another class have.
      Probe.write(dir, "app/models/named.rb", "class Named\n  define_method(ENV[\"NAME\"] || \"x\") { 1 }\nend\n")
      assert_equal "::String", taken(dir)
      # A `proc` of the app's own may give a name.
      ["  scope :proc, ->(*) { ENV[\"VERB\"] }\n", "  define_singleton_method(ENV[\"NAME\"] || \"x\") { ENV[\"VERB\"] }\n",
       "  extend(Module.new { def proc(&) = ENV[\"VERB\"] || super })\n", "  [Object].each { |klass| klass.class_eval { def proc(&) = ENV[\"VERB\"] || super } } if ENV[\"NO\"]\n", "  extend(Module.new { define_method(ENV[\"NAME\"] || \"x\") { |&_| ENV[\"VERB\"] } })\n"].each do |more|
        Probe.write(dir, BASKET, basket(more))
        assert_nil taken(dir), more
      end
    end
  end

  # What the first parameter of the private method takes.
  def taken(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("parameters").find { _1["owner"] == "::GreetsHelper" && _1["parameter"] == "word" }&.fetch("type")
  end
end
