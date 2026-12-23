# frozen_string_literal: true

require "test_helper"
require "sigfactory/every_value"
require "sigfactory/facts"

# Which names every value of an app answers alike, by the app's texts.
class EveryValueTest < Minitest::Test
  # What may give some value another body of `nil?`, or a stub of it.
  AWAY = {
    "a def" => "class Order\n  def nil? = 1\nend\n",
    "a def on one object" => "def ORDER.nil? = 1\n",
    "define_method" => "Order.define_method(:nil?) { 1 }\n",
    "an alias" => "class Order\n  alias nil? size\nend\n",
    "a reader by a struct" => "Row = Struct.new(:nil?)\n",
    "a refinement" => "module Calm\n  refine(Order) { def nil? = 1 }\nend\n",
    "an interpolated name" => "NAMES.each { |x| Order.define_method(\"ni\#{x}l?\") { 1 } }\n",
    "a string run as code" => "Order.class_eval(\"def nil? = 1\")\n",
    "a stub" => "allow(order).to receive(:nil?).and_return(1)\n",
    "a stub by a string" => "allow(order).to receive(\"nil?\").and_return(1)\n",
    "a double" => "order = double(nil?: 1)\n",
    "a double by a string" => "order = double(\"nil?\" => 1)\n",
    "an open struct" => "order = OpenStruct.new(nil?: 1)\n",
    "a sent definer" => "Order.send(:define_method, :nil?) { 1 }\n",
    "a class with no method of Ruby's" => "class Bare < BasicObject\n  def method_missing(name, *) = name\nend\n",
    "a call with other arguments" => "x.nil?(1)\n",
    "a call with any arguments" => "x.nil?(*list)\n",
    "a mock of a name in hand" => "Minitest::Mock.new.expect(name, 1)\n",
    "a mock of the name" => "Minitest::Mock.new.expect(:nil?, 1)\n",
    "an undefined method" => "class Order\n  undef_method(*instance_methods)\nend\n"
  }.freeze

  # What gives no value another body.
  KEPT = {
    "nothing" => "",
    "calls" => "x.nil?\n!x\n",
    "a block pass" => "orders.reject(&:nil?)\n",
    "a send" => "order.public_send(:nil?)\norder.try(:nil?)\n",
    "an assertion" => "assert_predicate order, :nil?\n",
    "another def" => "class Order\n  def none? = 1\nend\n",
    "a prepend" => "Order.singleton_class.prepend Named\nOrder.prepend(PARTS.fetch(0))\n",
    "a mock of another name" => "Minitest::Mock.new.expect(:size, 1)\n",
    "a value in a string" => "\"\#{x}nil?\#{y}\"\n",
    "another string" => "\"nil? is a method\"\n",
    "a factory" => "FactoryBot.define do\n  factory :order do\n    number { nil }\n    sequence(:name) { |n| n }\n    after(:create) { |order, held| order.save if held.nil? }\n    trait(:paid) { paid { true } }\n  end\nend\n"
  }.freeze

  # The texts that may hand on an object of a library that answers any name.
  HELD = {
    "Jbuilder" => [
      "module Kept\n  def keep = Cache.write(self)\nend\nJbuilderTemplate.prepend(Kept)\n", "module Kept\n  def keep = Cache.write(array!)\nend\nJbuilderTemplate.prepend(Kept)\n",
      "JbuilderTemplate.prepend(Unknown)\n", "\"Jbuilder\".constantize\n", "json = Jbuilder.new\n", "Jbuilder.encode { |json| json.a 1 }\n"],
    "Builder" => ["xml = Builder::XmlMarkup.new\n", "orders.to_xml { |xml| xml.a }\n"],
    "ScoutApm" => ["ScoutApm::Environment.instance.app_server_integration\n"],
    "XPath" => ["XPath.descendant(:a)\n", "Capybara.add_selector(:row) { xpath { |a| a } }\n"],
    "YARD" => ["YARD::Registry.all\n"],
    "RSpec::Mocks" => ["x = allow_any_instance_of(Order).to receive(:a)\nkeep(x)\n", "def stub = allow_any_instance_of(Order).to(receive(:a))\n"],
    "ActiveRecord::Transaction" => [
      "Order.transaction { |held| keep(held) }\n", "Order.transaction { keep(_1) }\n", "Order.transaction { keep(it) }\n", "Order.transaction(&block)\n", "keep(Order.current_transaction)\n",
      "x.is_a?(ActiveRecord::ConnectionAdapters::RealTransaction) || ActiveRecord::Transaction\n"
    ],
    "Vips" => [
      "keep(Vips::Image.new_from_file(path))\n", "image = Vips::Image.new_from_file(path)\nkeep(image)\n", "image = Vips::Image.new_from_file(path)\nkeep(image.resize(2))\n", "x = !Vips::Image.black(1, 1)\n",
      "@image = Vips::Image.black(1, 1)\n", "def image = Vips::Image.black(1, 1)\n", "Vips::Image.black(1, 1).mutate { |held| keep(held) }\n", "KINDS = [Vips::Image]\n", "include Vips\n", "keep(Vips)\n",
      "ImageProcessing::Vips.source(file).call(save: false)\n", "read_image { |image| keep(image) }\n", "test(\"a\") { x = [Vips::Image.black(1, 1)] }\n"
    ],
    "FactoryBot" => [
      "FactoryBot.define do\n  factory(:order) { |it| it.nil? }\nend\n", "FactoryBot.define do\n  factory(:order) { keep(self) }\nend\n",
      "FactoryBot.register_strategy(:json, Json)\n", "FactoryBot::NullObject.new([])\n"
    ]
  }.freeze

  JSON = "__already_defined = defined?(json); json||=JbuilderTemplate.new(self); %s\n      json.target! unless (__already_defined && __already_defined != \"method\")"
  XML = "xml = xml = ::Builder::XmlMarkup.new(indent: 2, target: output_buffer.raw);%s;output_buffer.to_s"

  # The texts that name such a library and hand nothing of it on.
  NAMED = {
    "Jbuilder" => ["# Jbuilder keeps its own cache\nrequire \"jbuilder/jbuilder_template\"\n", "module Kept\n  private\n\n  def keep(key) = @context.cache.write(key, yield)\nend\nJbuilderTemplate.prepend(Kept)\n"],
    "ScoutApm" => ["ScoutApm::Context.add(user: 1)\n"],
    "RSpec::Mocks" => ["it \"a\" do\n  allow_any_instance_of(Order).to receive(:a)\n  allow_any_instance_of(Order).to receive(:a).and_return(1)\nend\n"],
    "ActiveRecord::Transaction" => ["Order.transaction { save }\nOrder.current_transaction.after_commit { save }\n", "class Transaction\nend\nTransaction.new\n"],
    "Vips" => [
      "gem \"image_processing\"\n", "ActiveStorage::Transformers::Vips\nVips.block_untrusted(true)\n", "keep(Vips::Image.new_from_file(path).webpsave_buffer)\n", "image = Vips::Image.new_from_file(path)\nimage = image.resize(2) if image.bands > 3\nkeep(image.width)\n",
      "assert_raises(Vips::Error) { Vips::Image.public_send(name, path) }\n", "rescue_from(Vips::Error)\n"
    ]
  }.freeze

  # A template of each handler with whether its builder stays a receiver.
  TEMPLATES = {
    ["jbuilder", "json.a 1\njson.b { json.c 2 }\njson.array!(@list) { |one| json.d one.nil?; keep(one) }\njson.e(@list) { |one| keep(one) }"] => true,
    ["jbuilder", "json.a { |inner| inner.b 1 }\njson.a.b 1"] => true,
    ["jbuilder", "keep(json)"] => false,
    ["jbuilder", "json.partial! \"a\", json: json"] => false,
    ["jbuilder", "x = json\nx.a 1"] => false,
    ["jbuilder", "x = json.a\nkeep(x)"] => false,
    ["jbuilder", "keep(json.a)"] => false,
    ["jbuilder", "json.nil?"] => false,
    ["jbuilder", "json.a { |inner| keep(inner) }"] => false,
    ["jbuilder", "json.a { keep(_1) }"] => false,
    ["jbuilder", "json.a { keep(it) }"] => false,
    ["jbuilder", "json.a(&@block)"] => false,
    ["jbuilder", "json.set!(:a) { |inner| keep(inner) }"] => false,
    ["jbuilder", "json = @other\njson.a 1"] => false,
    ["jbuilder", "[json].each { |x| keep(x) }"] => false,
    ["builder", "xml.a 1\nxml.b(1) { |b| b.c }\nxml << render(@order)"] => true,
    ["builder", "xml.b do\n  @list.each { |one| xml.c one.name }\nend"] => true,
    ["builder", "xml.b(1) { |b| keep(b) }"] => false,
    ["builder", "keep(xml)"] => false
  }.freeze

  def test_a_text_that_may_give_a_value_another_body_takes_the_name_away
    left = AWAY.select { |_, text| value(text).names.key?("nil?") }

    assert_empty left.keys
  end

  def test_the_other_texts_keep_every_name
    lost = KEPT.filter_map { |label, text| [label, value(text).reasons.compact] unless value(text).names.size == 9 }

    assert_empty lost
  end

  def test_what_the_booted_app_says_decides
    given = value("", answers.merge("nil?" => answer("bool?"), "blank?" => answer(nil, held: "Odd#blank? (odd odd.rb:1)")))

    assert_equal "bool?", given.names.fetch("nil?")
    assert_equal "bool", given.names.fetch("!")
    refute given.names.key?("blank?")
    assert_equal "of Odd#blank? (odd odd.rb:1)", given.reasons.fetch("blank?")
  end

  # The boot loaded the class, so what the class answers is in its answers.
  def test_a_class_that_the_boot_loaded_is_in_what_the_booted_app_says
    text = "class Bare < BasicObject\nend\n"

    refute value(text).names.key?("nil?")
    assert value(text, ran: Set["a.rb"]).names.key?("nil?")
  end

  def test_a_library_that_answers_any_name_counts_where_the_app_may_hold_its_object
    HELD.each do |library, texts|
      given = answers.merge("nil?" => answer("bool", apart: [library]))

      assert value("x.nil?\n", given).names.key?("nil?"), library
      texts.each do |text|
        refute value(text, given).names.key?("nil?"), text
        assert value(text, given).names.key?("!"), text
      end
    end
  end

  def test_a_text_that_only_names_a_library_keeps_the_name
    NAMED.each do |library, texts|
      texts.each { |text| assert value(text, answers.merge("nil?" => answer("bool", apart: [library]))).names.key?("nil?"), text }
    end
  end

  def test_a_template_keeps_its_builder_to_itself
    TEMPLATES.each do |(handler, text), kept|
      library, code = handler == "jbuilder" ? ["Jbuilder", JSON] : ["Builder", XML]
      template = Struct.new(:path, :handler, :code).new("a", handler, format(code, text))

      assert_equal kept, value("", answers.merge("nil?" => answer("bool", apart: [library])), templates: [template]).names.key?("nil?"), text
    end
  end

  def test_a_template_that_no_one_read_may_hand_its_builder_on
    template = Struct.new(:path, :handler, :code).new("a", "jbuilder", nil)

    refute value("", answers.merge("nil?" => answer("bool", apart: ["Jbuilder"])), templates: [template]).names.key?("nil?")
  end

  private

  def answer(gives, held: nil, apart: []) = Sigfactory::Facts::EveryAnswer.new(gives: gives, held: held, apart: apart)

  def answers = Sigfactory::EveryValue::NAMES.to_h { [_1, answer("bool")] }

  def value(text, given = answers, ran: Set[], templates: [])
    texts = { "a.rb" => text }
    Sigfactory::EveryValue.new(given, Sigfactory::Redefined.definitions(texts), texts, ran, templates)
  end
end
