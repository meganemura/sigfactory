# frozen_string_literal: true

require "test_helper"
require "sigfactory/rails/form_writes"

# What code run after the boot may change of an attribute of
# ActiveModel::Attributes, by the name of the attribute, nil for any.
class FormWritesTest < Minitest::Test
  FormWrites = Sigfactory::FormWrites
  FORM = "app/forms/order_form.rb"

  def found(texts, mixed: Set.new, ran: texts.keys.to_set)
    boot = Sigfactory::ClosedWorld.boot(texts, {}, Sigfactory::Redefined.definitions(texts))
    known = FormWrites::Known.new(ran:, boot:, mixed:, family: Set["OrderForm", "Paged", "Object", "Kernel"], held: Set["OrderForm", "Paged", "Order", "Object", "Kernel", "String"], declaring: Set.new)
    FormWrites.of(texts, known)
  end

  def of(text, **) = found({ "app/models/changer.rb" => text }, **)
  def in_method(code, **) = of("class Order\n  def change(value)\n    #{code}\n  end\nend\n", **)

  def test_what_the_boot_ran_changes_nothing
    assert_empty found({ FORM => <<~RUBY })
      class OrderForm
        include ActiveModel::Attributes
        attribute :quantity, :integer
        alias_attribute :amount, :quantity
        normalizes :label, with: ->(label) { label.strip }
        def self.money(name) = attribute(name, :decimal)
      end
    RUBY
  end

  def test_a_changer_that_its_literal_hides
    ['OrderForm.send(:"attri\x62ute", value)', 'OrderForm.send("attri" "bute", value)', 'OrderForm.public_method(:"attribut#{"e"}")', 'value.instance_eval "@attr\x69butes = nil"',
     "value.instance_eval <<~CODE\n  @attributes = \#{value}\nCODE"].each { |code| assert_equal [nil], in_method(code).keys, code }
  end

  # A class method that declares what it is told to is read where it is
  # called: in a class body that the boot ran, or later.
  def test_a_class_method_that_declares_an_attribute
    macro = "class OrderForm\n  def self.money(name) = attribute(name, :decimal)\n  def self.price(name) = money(name)\n  price :fee\nend\n"
    assert_empty found({ FORM => macro })
    nested = "module Priced\n  module ClassMethods\n    def money(name) = attribute(name, :decimal)\n  end\nend\n"
    ["OrderForm.price(:quantity)", "OrderForm.send(:money, :quantity)"].each do |code|
      later = "class Order\n  def change = #{code}\nend\n"
      assert_equal({ nil => "app/models/order.rb:2" }, found({ FORM => macro, "app/models/order.rb" => later }), code)
    end
    assert_equal({ nil => "app/models/order.rb:2" }, found({ FORM => nested, "app/models/order.rb" => "class Order\n  def change = OrderForm.money(:quantity)\nend\n" }))
  end

  def test_a_class_body_that_the_boot_did_not_run
    text = "class TextForm < OrderForm\n  attribute :quantity, :string\nend\n"
    assert_equal({ "quantity" => "test/text_form_test.rb:2" }, found({ "test/text_form_test.rb" => text }, ran: Set.new))
    assert_empty found({ "test/text_form_test.rb" => text.sub("OrderForm", "Order") }, ran: Set.new), "a class below one that is no form"
  end

  def test_a_declaration_in_a_method_names_its_attribute
    ["OrderForm.attribute(:quantity, :string)", "value.attribute(\"quantity\", :string)", "OrderForm.alias_attribute(:quantity, :label)",
     "OrderForm.normalizes(:quantity, with: value)"].each do |code|
      assert_equal({ "quantity" => "app/models/changer.rb:3" }, in_method(code), code)
    end
  end

  def test_what_the_text_does_not_say_is_any_attribute
    [
      "OrderForm.attribute(value, :string)", "OrderForm.send(:attribute, :quantity, :string)", "OrderForm.public_send(\"alias_attribute\", :a, :b)",
      "OrderForm.class_eval(\"attribute :quantity, :string\")", "OrderForm.undefine_attribute_methods", "OrderForm.define_attribute_method(\"label\", as: \"quantity\")",
      "OrderForm._default_attributes.write_cast_value(\"quantity\", 1)", "value.instance_values", "value.instance_variable_get(\"@attributes\")",
      "value.instance_variable_get(value)", "value.instance_variable_set(\"@\#{value}\", 1)", "value.send(:instance_variable_set, value, 1)",
      "value.method(:instance_variable_get)", "value.instance_variable_set(:@scale, 0)", "value.instance_eval { @attributes = nil }", "Marshal.load(value)"
    ].each { |code| assert_equal({ nil => "app/models/changer.rb:3" }, in_method(code), code) }
  end

  # A text that is run and not shown may change any attribute of the class
  # it runs on, and of every form where it runs in a frame.
  def test_code_that_the_text_does_not_show
    [
      "OrderForm.class_eval(File.read(value))", "value.instance_eval(File.read(value))", "OrderForm.send(:class_eval, value)", "eval(value)", "value.eval(value)",
      "OrderForm.class_eval(\"attr_reader :\#{value}\")", "OrderForm.method(:class_eval).call(value)"
    ].each { |code| assert_equal({ nil => "app/models/changer.rb:3" }, in_method(code), code) }
    ["Order.class_eval(value)", "OrderForm.class_eval { value }", "OrderForm.class_eval(\"def other = 1\")", "instance_eval(value)"].each { |code| assert_empty in_method(code), code }
    evaluated = "  class_eval <<~TEXT\n    def \#{NAME} = 1\n  TEXT\n"
    assert_empty found({ FORM => "class OrderForm\n#{evaluated}end\n" }), "the boot ran it"
    concern = "module Paged\n  extend ActiveSupport::Concern\n  included do\n#{evaluated}  end\nend\n"
    assert_empty of(concern)
    assert_equal({ nil => "app/models/changer.rb:4" }, of(concern, mixed: Set["Paged"]))
  end

  def test_the_set_written_in_a_form_or_in_a_module_of_one
    write = "  def raw!(value) = @attributes.write_cast_value(\"quantity\", value)\n"
    assert_equal({ nil => "app/models/changer.rb:2" }, of("class OrderForm\n#{write}end\n"))
    assert_equal({ nil => "app/models/changer.rb:2" }, of("module Paged\n#{write}end\n"))
    assert_empty of("class Order\n#{write}end\n"), "another class has its own @attributes"
  end

  def test_a_module_that_only_later_code_mixes_in
    text = "module Priced\n  extend ActiveSupport::Concern\n  included { attribute :quantity, :string }\nend\n"
    assert_empty of(text)
    assert_equal({ "quantity" => "app/models/changer.rb:3" }, of(text, mixed: Set["Priced"]))
    assert_equal({ "quantity" => "app/models/changer.rb:3" }, of(text, mixed: nil), "any module")
  end

  def test_words_that_only_look_like_a_changer
    [
      "{ attribute: 1 }", "{ \"attribute\" => value }", "attribute(value)", "self.attribute(value)", "\"the attribute is blank\"",
      "instance_variable_set(\"@shown\", value)", "value.instance_variable_get(:@shown)", "@attributes = value"
    ].each { |code| assert_empty in_method(code), code }
  end

  # A changer that a new Active Model adds shows here before a form's type
  # rests on it.
  def test_the_changers_are_the_ones_the_installed_active_model_defines
    path = Dir[File.join(File.dirname(Gem.loaded_specs.fetch("activesupport").full_gem_path), "activemodel-*"), *Dir[File.join(bundle, "**/gems/activemodel-*")]].max or return skip("the shop's bundle is not installed")
    files = %w[attributes.rb attribute_registration.rb attribute_methods.rb attributes/normalization.rb].map { File.join(path, "lib/active_model", _1) }.select { File.file?(_1) }
    defined = files.flat_map { |file| File.read(file).scan(/^ +def ([a-z_]+[!=]?)/).flatten }.uniq
    changing = defined.grep(/\A(?!_)(?:.*(?:define|alias|decorat|normaliz|prefix|suffix|affix).*|attribute)\z/)
    # They read the class, or work on one object's own value.
    reading = %w[attribute_alias normalize_attribute normalize_value_for normalize_changed_in_place_attributes normalized_attribute_changed_in_place normalize aliases_by_attribute_name define_proxy_call define_call define_method_attribute=]
    assert_empty changing - reading - FormWrites::CHANGERS.map(&:to_s)
  end

  # The folder the shop's bundle is installed in, as its settings say.
  def bundle
    config = File.join(Shop::DIR, ".bundle/config")
    (File.read(config)[/^BUNDLE_PATH: "?([^"\n]+)/, 1] if File.file?(config)) || "none"
  end
end
