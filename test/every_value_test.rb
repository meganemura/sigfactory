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
    "a name in hand" => "class Order\n  def make(name) = define_singleton_method(name) { 3 }\nend\n",
    "a string of code with a name in hand" => "class Order\n  def self.make(name) = class_eval(\"def \#{name} = 3\")\nend\nOrder.make(params[:name])\n",
    "a string of code with the name" => "class Order\n  def self.make(name) = class_eval(\"def \#{name}? = 3\")\nend\nOrder.make(:nil)\n",
    "a call by a name in hand" => "def call(name, given) = Order.public_send(name, given)\ncall(:define_method, 1)\n",
    "a method_missing on one object" => "def HELD.method_missing(*) = 3\n",
    "a struct of parsed names" => "def make(text) = JSON.parse(text, object_class: OpenStruct)\n",
    "a struct of a hash in hand" => "OpenStruct.new(row)\n",
    "a struct with a name written later" => "row = OpenStruct.new(a: 1)\nrow[key] = 1\n",
    "a struct by its name" => "\"OpenStruct\".constantize.new(row)\n",
    "a string that takes a method away" => "Order.class_eval(\"undef to_s\")\n",
    "an undefined method by its name" => "class Order\n  undef_method :nil?\nend\n",
    "an undef" => "class Order\n  undef nil?\nend\n",
    "a struct in the place of ENV" => "Object::ENV = OpenStruct.new(a: 1)\nENV[key] = 1\n",
    "a struct that a stub puts in the place of ENV" => "stub_const(\"ENV\", OpenStruct.new(a: 1))\nENV[key] = 1\n",
    "a struct written by send" => "row = OpenStruct.new(a: 1)\nrow.send(:[]=, key, 1)\n",
    "a struct written by a list" => "row = OpenStruct.new(a: 1)\nrow.public_send(*list)\n",
    "a struct written by a method object" => "row = OpenStruct.new(a: 1)\nrow.method(:[]=).call(key, 1)\n",
    "a struct under the name of Ruby's ENV" => "ENV = OpenStruct.new(a: 1)\nENV[key] = 1\n",
    "a struct set as ENV" => "Crate.const_set(:ENV, OpenStruct.new(a: 1))\nENV[key] = 1\n",
    "a struct in a constant" => "ROWS = OpenStruct.new(a: 1)\nROWS[key] ||= 1\n",
    "a struct in a block of a Hash" => "Hash.new { |row, key| row = OpenStruct.new(a: 1); row[key] = 1; row }\n",
    "a struct in a text of YAML" => "YAML.unsafe_load(text)\n",
    "a struct in marshaled data" => "Marshal.load(text)\n",
    "a document of YAML that is kept" => "YAML.load_stream(file) { |document| keep(document) }\n",
    "a document of YAML with a new value" => "YAML.load_stream(file) { |document| document = OTHER; keep(document[:a]) }\n",
    "a send of a kind on self" => "class Order\n  def make(kind, name) = send(kind, name) { 3 }\nend\n",
    "a send of a list on self" => "class Order\n  def make(list) = send(*list) { 3 }\nend\n",
    "a question by a name in hand" => "class Order\n  def self.ask(names) = names.each { |name| define_method(:\"\#{name}?\") { 3 } }\nend\n",
    "an undefined method" => "class Order\n  undef_method(*instance_methods)\nend\n"
  }.freeze

  # What gives no value another body.
  KEPT = {
    "nothing" => "",
    "rows of YAML" => "YAML.load_stream(file) { |document| document[\"name\"].constantize.insert_all!(document[\"rows\"]) }\n",
    "plain YAML" => "YAML.load_file(path)\n",
    "a copy" => "Marshal.load(Marshal.dump(order))\nMarshal.dump(order)\n",
    "a send of a literal on self" => "class Order\n  def make(name) = send(:keep, name)\nend\n",
    "a size by a name in hand" => "class Order\n  def self.ask(names) = names.each { |name| define_method(:\"\#{name}_size\") { 3 } }\nend\n",
    "calls" => "x.nil?\n!x\n",
    "a block pass" => "orders.reject(&:nil?)\n",
    "a send" => "order.public_send(:nil?)\norder.try(:nil?)\n",
    "an assertion" => "assert_predicate order, :nil?\n",
    "an alias of the name" => "class Order\n  alias none? nil?\nend\n",
    "a removed method of another name" => "Order.singleton_class.remove_method(:make!)\nclass Order\n  undef size\nend\n",
    "an option of encode" => "text.encode(\"UTF-8\", invalid: :replace, undef: :replace)\n",
    "another def" => "class Order\n  def none? = 1\nend\n",
    "a prepend" => "Order.singleton_class.prepend Named\nOrder.prepend(PARTS.fetch(0))\n",
    "a mock of another name" => "Minitest::Mock.new.expect(:size, 1)\n",
    "a value in a string" => "\"\#{x}nil?\#{y}\"\n",
    "another string" => "\"nil? is a method\"\n",
    "a string of code with a name written elsewhere" => "class Order\n  def self.make(name) = class_eval(\"def \#{name} = 3\")\n  make :size\nend\n",
    "a call by a name written elsewhere" => "def call(name, given) = Order.public_send(name, given)\ncall(:sum, 1)\n",
    "a string of bytes" => "BYTES = [\"\\xff\\xfe\", \"A\\xff\"]\nOpenStruct.new(a: 1)\n",
    "a struct beside an ENV and a hash that a constant names" => "ROWS = {}\nOpenStruct.new(a: 1)\nENV[key] ||= key\nROWS[key] = 1\n",
    "a struct with its names" => "OpenStruct.new(a: 1)\ncounts = Hash.new { |hash, key| hash[key] = 0 }\ncounts[key] = 1\n",
    "a struct, and ENV by a name in hand" => "OpenStruct.new(a: 1)\nENV[key] ||= \"a\"\nENV[key] = \"b\"\n",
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
    "Parslet" => ["class Query < Parslet::Parser\n  rule(:word) { match(\"a\").present? }\nend\n"],
    "RSpec::Be" => ["def three = (be == 3)\n", "x = be\n", "keep(a_value)\n", "RSpec::Matchers.alias_matcher :a_flag, :be\n", "send(\"be\")\n", "RSpec::Matchers::BuiltIn::Be.new\n", "be(*list)\n", "other.to be\n"],
    "RSpec::Mocks" => ["x = allow_any_instance_of(Order).to receive(:a)\nkeep(x)\n", "def stub = allow_any_instance_of(Order).to(receive(:a))\n"],
    "ActiveRecord::Transaction" => [
      "ActiveSupport::Notifications.subscribe(\"sql.active_record\") { |*, payload| keep(payload[:transaction]) }\n", "ActiveSupport::Notifications.subscribe(/active_record/) { |*, payload| keep(payload) }\n",
      "ActiveSupport::Notifications.subscribe(\"sql.active_record\") { |event| event.payload.each_value { keep(_1) } }\n", "ActiveSupport::Notifications.subscribe(\"sql.active_record\", Watcher.new)\n",
      "ActiveSupport::Notifications.subscribe { |*given| keep(given) }\n", "Watcher.attach_to :active_record\nclass Watcher < ActiveSupport::Subscriber\nend\n",
      "Order.send(:transaction) { |held| held }\n", "Order.method(:transaction).call { |held| held }\n",
      "Order.transaction { |held| keep(held) }\n", "Order.transaction { keep(_1) }\n", "Order.transaction { keep(it) }\n", "def run(&block) = Order.transaction(&block)\n", "keep(Order.current_transaction)\n",
      "x.is_a?(ActiveRecord::ConnectionAdapters::RealTransaction) || ActiveRecord::Transaction\n"
    ],
    "Ractor" => ["Ractor.new { 1 }\n"],
    "Vips" => [
      "image = Vips::Image.find_load(path)\nlogo = Vips::Image.new_from_file(path)\nimage.insert(logo, 0)\n",
      "\"Vips::Image\".constantize.new_from_file(path)\n", "Object.const_get(:Vips)::Image.new_from_file(path)\n", "Vips::Image.new_from_file(path).instance_eval { keep(self) }.size\n",
      "keep(Vips::Image.new_from_file(path))\n", "image = Vips::Image.new_from_file(path)\nkeep(image)\n", "image = Vips::Image.new_from_file(path)\nkeep(image.resize(2))\n", "x = !Vips::Image.black(1, 1)\n",
      "@image = Vips::Image.black(1, 1)\n", "def image = Vips::Image.black(1, 1)\n", "Vips::Image.black(1, 1).mutate { |held| keep(held) }\n", "KINDS = [Vips::Image]\n", "include Vips\n", "keep(Vips)\n",
      "image = Vips::Image.new_from_file(path)\nlogo = Vips::Image.new_from_file(path)\nkeep(image.insert(logo, 0, 0))\n", "image = Vips::Image.new_from_file(path)\nlogo = Vips::Image.new_from_file(path)\nlist.insert(logo, 0)\n", "image = Vips::Image.new_from_file(path)\nlogo = Vips::Image.new_from_file(path)\nimage = []\nimage.insert(0, logo)\n", "image = Vips::Image.new_from_file(path)\nlogo = Vips::Image.new_from_file(path)\ndef a(image) = image.insert(logo, 0)\n",
      "image = Vips::Image.new_from_file(path)\nlogo = Vips::Image.new_from_file(path)\nimage.keep(logo)\n", "image = Vips::Image.new_from_file(path)\nlogo = Vips::Image.new_from_file(path)\njoined = image.insert(logo, 0, 0)\nkeep(joined)\n",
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
    "Jbuilder" => ["test \"Jbuilder keeps its cache\" do\nend\n", "# Jbuilder keeps its own cache\nrequire \"jbuilder/jbuilder_template\"\n", "module Kept\n  private\n\n  def keep(key) = @context.cache.write(key, yield)\nend\nJbuilderTemplate.prepend(Kept)\n"],
    "ScoutApm" => ["ScoutApm::Context.add(user: 1)\n"],
    "RSpec::Be" => ["it \"has to be three\" do\n  expect(size).to be > 3\n  expect(size).not_to be\n  expect(size).to be(3)\n  expect(size).to be_nil\nend\n"],
    "RSpec::Mocks" => ["it \"a\" do\n  allow_any_instance_of(Order).to receive(:a)\n  allow_any_instance_of(Order).to receive(:a).and_return(1)\nend\n"],
    "ActiveRecord::Transaction" => [
      "ActiveSupport::Notifications.subscribe(\"sql.active_record\") { |event| warn(event.payload[:sql]) if event.duration > 1 }\n",
      "def run(&block)\n  count = 0\ncounter = ->(*, payload) { count += 1 unless payload[:name] == \"SCHEMA\" }\nActiveSupport::Notifications.subscribed(counter, \"sql.active_record\", &block)\nend\n",
      "ActiveSupport::Notifications.subscribed(->(event) { keep(event.payload) }, \"render.action_view\") { get(path) }\n", "DatabaseCleaner.strategy = :transaction\n",
      "Order.transaction { save }\nOrder.current_transaction.after_commit { save }\n", "class Transaction\nend\nTransaction.new\n"],
    "Vips" => [
      "gem \"image_processing\"\n", "ActiveStorage::Transformers::Vips\nVips.block_untrusted(true)\n", "keep(Vips::Image.new_from_file(path).webpsave_buffer)\n", "image = Vips::Image.new_from_file(path)\nimage = image.resize(2) if image.bands > 3\nkeep(image.width)\n",
      "image = Vips::Image.new_from_buffer(data, \"\")\nlogo = Vips::Image.new_from_file(path)\nlogo = logo.resize(1.0 / logo.height) if logo.height > image.height / 5\njoined = image.insert(logo, 0, image.height)\njoined.write_to_buffer(\".png\")\n",
      "def blocked(name) = assert_raises(Vips::Error) { Vips::Image.public_send(name, path) }\nblocked(:magickload)\n", "rescue_from(Vips::Error)\n"
    ]
  }.freeze

  # The methods of a library that define one by a name they are handed.
  DEFINERS = [
    ["ActiveRecord::Scoping::Named::ClassMethods", "scope", "module", ["0"], { extended: true, keywords: true }],
    ["Data", "define", "singleton", ["0+"], {}],
    ["Struct", "new", "singleton", ["0+"], {}],
    ["Tools::DSL", "let", "module", ["0"], {}],
    ["Tools::Row", "attach", "class", ["1"], {}],
    ["Tools::Keys", "assign", "module", ["0"], { hidden: true }],
    ["Module", "mattr_accessor", "core", %w[0+ prefix:], { keywords: true }]
  ].map do |owner, name, kind, places, given|
    Sigfactory::NameDefiners::Definer.new(owner: owner, name: name, kind: kind, places: places, hidden: false, keywords: false, within: false, extended: false, **given)
  end.freeze

  # The texts that hand such a method a name in hand.
  HANDED = [
    "class Order\n  def self.make(names) = Data.define(*names)\nend\n", "def make(name) = Struct.new(name)\n", "KIND = Data\ndef make(name) = KIND.define(name)\n", "kind = Data\nkind.define(*names)\n",
    "class Order\n  def self.make(name) = scope(name, -> { all })\nend\n", "Order.scope(name, -> { all })\n", "kind.scope(name.to_sym)\n", "Order.send(:scope, name)\n", "kind.scope(\"n\#{x}?\")\n",
    "class Order\n  def self.scope(name) = super\nend\n", "class Order\n  def self.scope(name, body) = super(name, body)\nend\n", "describe Order do\n  let(name) { 1 }\nend\n",
    "class Coupon::Order\n  def self.scope(*) = 1\nend\nclass Order\n  def self.make(name) = scope(name)\nend\n", "class Coupon::Order\n  def self.scope(*) = 1\nend\nOrder.scope(name)\n",
    "module Coupon\n  class Order::Row\n    def self.scope(*) = 1\n    def self.make(name) = scope(name)\n  end\nend\n",
    "class Coupon::Data\n  def self.define(*) = 1\nend\nData.define(*names)\n", "class Order\n  def scope(*) = 1\n  def self.make(names) = names.each { |name| scope(name) }\nend\n",
    "class Maker\n  def self.scope(*) = 1\n  def scope(*) = 1\n  def go(name) = Order.class_eval { scope(name) }\nend\n", "class Maker\n  def self.scope(*) = 1\n  def scope(*) = 1\n  def go(name) = Order.open { scope(name) }\nend\n",
    "class Maker\n  def scope(*) = 1\n  def go(name) = keep(-> { scope(name) })\nend\n", "class Maker\n  def scope(*) = 1\n  def go(name) = Order.each { scope(name) }\nend\ndef Order.each(&block) = class_exec(&block)\n",
    "class Order\n  KIND ||= Data\n  def self.make(names) = KIND.define(*names)\nend\n", "Order::KIND = Data\nOrder::KIND.define(*names)\n", "Order.const_set(:KIND, Data)\nOrder::KIND.define(*names)\n",
    "class Order\n  def self.new = Data\nend\nkind = Order.new\nkind.define(*names)\n", "class Order\n  def self.scope(*) = 1 if OLD\n  def self.make(name) = scope(name)\nend\n",
    "class Order\n  def self.scope(*) = 1\n  singleton_class.remove_method(:scope)\n  def self.make(name) = scope(name)\nend\n",
    "class Order\n  def self.scope(*) = 1\n  def self.make(name) = scope(name)\nend\nclass Paid < Order\n  extend Tools\nend\n",
    "row.attach(1, name)\n", "order.send(:assign, name)\n", "mattr_accessor name\n", "mattr_accessor :a, prefix: name\n", "mattr_accessor :a, **options\n", "def make(...) = Data.define(...)\n"
  ].freeze
  # The ones that hand it no such name, or reach another method.
  UNHANDED = [
    "Data.define(:page)\nStruct.new(:page, \"size\")\n", "scope :open, -> { where(open: true) }\n", "Order.scope(:open, body)\n", "kind.scope(\"by_\#{x}\")\n", "Order.scope :open, extending: name\n",
    "class Order\n  def attach(name, io) = io\n  def make(io) = attach(1, io)\nend\n", "class Order\n  def attach(name, io) = io\n  def make(list) = list.each.with_index(1) { |io, at| attach(at, io) }\nend\n", "class Order\n  def self.scope(name) = name\n  def self.make(name) = scope(name)\nend\n",
    "Page = Data.define(:name)\nPage.new(name)\nOrder.new(name)\n", "Order.define(name)\n", "class Order\n  def make(name) = let(name)\nend\n", "order.assign(name)\n", "row = Row.new(1)\nrow.scope(order)\n",
    "mattr_accessor :a, default: value\n", "class Order\n  def make(kind) = kind.scope(self)\nend\n", "row.attach(name)\n"
  ].freeze

  def test_a_name_in_hand_that_a_library_makes_a_method_by_takes_the_name_away
    left = HANDED.select { |text| value(text, definers: DEFINERS).names.key?("nil?") }

    assert_empty left
  end

  def test_another_value_for_such_a_method_keeps_every_name
    lost = UNHANDED.filter_map { |text| [text, value(text, definers: DEFINERS).reasons.compact.first] unless value(text, definers: DEFINERS).names.size == 11 }

    assert_empty lost
  end

  # The boot ran what stands in no def and no block, and the routes.
  def test_a_name_that_the_boot_handed_on_is_in_what_the_booted_app_says
    texts = ["class Order\n  scope name, -> { all }\nend\n", "Rails.application.routes.draw do\n  constraints(a: 1) { scope name }\nend\n"]
    texts.each do |text|
      assert value(text, ran: Set["a.rb"], definers: DEFINERS).names.key?("nil?"), text
      refute value(text, definers: DEFINERS).names.key?("nil?"), text
    end

    refute value("class Order\n  def self.make(name) = scope(name)\nend\n", ran: Set["a.rb"], definers: DEFINERS).names.key?("nil?")
  end

  # The def of a test's own class is not there when the app runs.
  def test_a_def_of_a_text_that_the_boot_left_out_hides_nothing_elsewhere
    texts = { "a.rb" => "class Order\n  def self.make(name) = scope(name)\nend\n", "b.rb" => "class Order\n  def self.scope(*) = 1\nend\n" }
    names = ->(ran) { Sigfactory::EveryValue.new(answers, [], texts, ran, [], DEFINERS).names }

    refute names.call(Set["a.rb"]).key?("nil?")
    assert names.call(Set["a.rb", "b.rb"]).key?("nil?")
  end

  def test_self_of_a_template_is_no_object_of_a_library
    template = Struct.new(:path, :handler, :code).new("a", "erb", "attach(1, name)")

    assert value("", templates: [template], definers: DEFINERS).names.key?("nil?")
    refute value("attach(1, name)", definers: DEFINERS).names.key?("nil?")
  end

  # The bash of `bin/setup` is no Ruby.
  def test_a_text_that_is_no_ruby_hands_nothing_on
    assert value("eval \"$(tool env)\nmattr_accessor name; fi\n", definers: DEFINERS).reasons.fetch("nil?").nil?
  end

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
    ["jbuilder", "json.a binding"] => false,
    ["jbuilder", "json.a { keep(binding.local_variable_get(:json)) }"] => false,
    ["jbuilder", "json.a send(:binding)"] => false,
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
    lost = KEPT.filter_map { |label, text| [label, value(text).reasons.compact] unless value(text).names.size == 11 }

    assert_empty lost
  end

  def test_what_the_booted_app_says_decides
    given = value("", answers.merge("nil?" => answer("bool?"), "blank?" => answer(nil, held: "Odd#blank? (odd odd.rb:1)")))

    assert_equal "bool?", given.names.fetch("nil?")
    assert_equal "bool", given.names.fetch("!")
    refute given.names.key?("blank?")
    assert_equal "of Odd#blank? (odd odd.rb:1)", given.reasons.fetch("blank?")
  end

  # The texts of files that the boot loaded, which make a class later that
  # has none of Ruby's own methods.
  LATER = [
    "class Crate\n  def self.make = Class.new(BasicObject) { def method_missing(*) = 3 }.new\nend\n",
    "class Crate\n  def bare = singleton_class.class_eval { instance_methods.each { |name| undef_method(name) } }\nend\n",
    "class Crate\n  def self.make = Class.new(Lib::Proxy).new\nend\n"
  ].freeze

  def test_a_class_that_a_loaded_file_makes_later_counts
    given = answers.merge("nil?" => answer("bool", bare: %w[BasicObject Proxy]))
    LATER.each { |text| refute value(text, given, ran: Set["a.rb"]).names.key?("nil?"), text }

    below = "class Crate < Proxy\n  def size = 3\nend\n"

    refute value(below, given).names.key?("nil?")
    assert value(below, given, ran: Set["a.rb"]).names.key?("nil?")
    assert value("class Crate < Proxy2\nend\n", given).names.key?("nil?")
  end

  def test_a_name_goes_with_the_ones_its_bodies_stand_on
    given = answers.merge("blank?" => answer("bool", leans: ["empty?"]))

    refute value("def text.empty? = 3\n", given).names.key?("blank?")
    assert value("def text.empty? = 3\n", given).names.key?("nil?")
  end

  def test_a_template_counts_as_a_text
    code = "Order.transaction { |held| @output_buffer.append = keep(held) }"
    template = Struct.new(:path, :handler, :code).new("a", "erb", code)

    refute value("", answers.merge("nil?" => answer("bool", apart: ["ActiveRecord::Transaction"])), templates: [template]).names.key?("nil?")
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

  def test_answering_files_rewrites_untyped_methods_and_keeps_needs_untyped
    files = {
      "string.rbs" => "class ::String\n  def present?: () -> untyped\n  def ==: (untyped) -> untyped\n  def to_s: () -> untyped\nend\n",
      Sigfactory::Signatures::NEEDS_PATH => "interface _Needs_present\n  def present?: () -> untyped\nend\n"
    }

    rewritten = Sigfactory::Signatures.answering_files(files, { "present?" => "bool", "==" => "bool?" })

    assert_equal "class ::String\n  def present?: () -> bool\n  def ==: (untyped) -> untyped\n  def to_s: () -> untyped\nend\n", rewritten.fetch("string.rbs")
    assert_equal files.fetch(Sigfactory::Signatures::NEEDS_PATH), rewritten.fetch(Sigfactory::Signatures::NEEDS_PATH)
    assert_equal files, Sigfactory::Signatures.answering_files(files, {})
    assert_equal files, Sigfactory::Signatures.answering_files(files, { "==" => "bool?" })
  end

  def test_loading_signatures_alone_loads_the_arity_table
    code = 'puts Sigfactory::Signatures.answering("def nil?: () -> untyped", {"nil?" => "bool"})'
    output, status = Open3.capture2e({ "RUBYOPT" => nil }, RbConfig.ruby, "-I#{File.expand_path("../lib", __dir__)}", "-rsigfactory/signatures", "-e", code)
    assert status.success?, output
    assert_equal "def nil?: () -> bool\n", output
  end

  def test_answers_leave_apart_bodies_and_interfaces_alone
    text = <<~RBS
      module ::ActiveRecord
        class Transaction
          def blank?: () ?{ (untyped) -> untyped } -> untyped
        end
        interface _Blank
          def blank?: () -> untyped
        end
        class Record
          def blank?: () -> untyped
        end
      end
    RBS
    expected = text.sub("class Record\n    def blank?: () -> untyped", "class Record\n    def blank?: () -> bool")
    assert_equal expected, Sigfactory::Signatures.answering(text, { "blank?" => "bool" })
  end

  def test_answering_keeps_other_arities_and_multi_overloads_untyped
    text = <<~RBS
      class ::ProbeBox
        def present?: () -> untyped
        def present?: (untyped tag) -> untyped
        def blank?: (tag: untyped) -> untyped
        def self.nil?: (untyped tag) -> untyped
        def eql?: (untyped other) -> untyped
        def eql?: (untyped a, untyped b) -> untyped
        def ==: () -> untyped | (untyped other) -> untyped
        def nil?: () -> untyped
                | (untyped other) -> untyped
      end
    RBS

    rewritten = Sigfactory::Signatures.answering(text, { "present?" => "bool", "blank?" => "bool", "nil?" => "bool", "eql?" => "bool", "==" => "bool" })

    assert_equal <<~RBS, rewritten
      class ::ProbeBox
        def present?: () -> bool
        def present?: (untyped tag) -> untyped
        def blank?: (tag: untyped) -> untyped
        def self.nil?: (untyped tag) -> untyped
        def eql?: (untyped other) -> bool
        def eql?: (untyped a, untyped b) -> untyped
        def ==: () -> untyped | (untyped other) -> untyped
        def nil?: () -> untyped
                | (untyped other) -> untyped
      end
    RBS
  end

  private

  def answer(gives, held: nil, apart: [], leans: [], bare: []) = Sigfactory::Facts::EveryAnswer.new(gives: gives, held: held, apart: apart, leans: leans, bare: bare)

  def answers = Sigfactory::EveryValue::NAMES.to_h { [_1, answer("bool")] }

  def value(text, given = answers, ran: Set[], templates: [], definers: [])
    texts = { "a.rb" => text }
    Sigfactory::EveryValue.new(given, Sigfactory::Redefined.definitions(texts), texts, ran, templates, definers)
  end
end
