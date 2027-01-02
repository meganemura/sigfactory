# frozen_string_literal: true

require_relative "test_helper"

class UnsharedObjectsTest < Minitest::Test
  CART = "class Cart\n  def put(item) = item\n  def self.pick(id) = id\nend\n"

  # What Ruby gives every class and object, as the booted app says it.
  ANSWERED = Class.instance_methods.map(&:to_s).freeze

  # What the texts do with Cart: the lines that may run a method of it, or
  # the reason it is not kept.
  def cart(*texts, spelled: [], hidden: [], above: [], body: CART, objects: %w[put], classes: %w[pick], names: ["Cart"], answered: ANSWERED, thrown: false, mixed: {}, settled: {})
    all = { "cart.rb" => body }
    texts.each_with_index { |text, at| text.is_a?(Hash) ? all.merge!(text) : all["#{at}.rb"] = text }
    family = Sigfactory::UnsharedObjects::Family.new(names: names, objects: objects.to_set, classes: classes.to_set, module: body.start_with?("module"), alone: true, thrown: thrown)
    kept, lost = Sigfactory::UnsharedObjects.new(all, spelled.to_set, hidden.to_set, above.to_set, answered: answered&.to_set, mixed: mixed, settled: settled).of([family])
    kept[family] || lost.fetch(family)
  end

  def held(*texts, **) = cart(*texts, **).then { _1.is_a?(String) ? _1 : _1.calls.to_a.map { |call| call.drop(1) }.sort }

  def handed?(...) = cart(...).is_a?(String)

  def test_the_calls_of_a_class_that_stays_in_the_app_are_listed
    assert_equal [[1, "new"], [2, "put"], [3, "pick"]], held("cart = Cart.new\ncart.put(1)\nCart.pick(2)\n")
    assert_equal [[1, "new"], [1, "put"]], held("Cart.new.put(1)")
    assert_equal [], held("total = 1")
  end

  # Each hands the object, or the class, to code that no text shows.
  def test_what_is_given_to_a_library_is_not_kept
    ["Registry.add(Cart.new)", "Registry.add(Cart)", "cart = Cart.new\nRegistry.add(cart)", "Registry.add(cart: Cart.new)", "Registry.add([Cart.new])",
     "Registry.add(*[Cart.new])", "queue << Cart.new", "config.cart = Cart", "$cart = Cart.new\nRegistry.add($cart)", "Cart.new => cart\nRegistry.add(cart)", "case Cart.new\nin Cart => cart then Registry.add(cart)\nend", "Cart.new in cart",
     "Registry.cart ||= Cart.new", "Registry.add(&Cart.new)",
     "Marshal.dump(Cart.new)", "Thread.new(Cart.new) { }", "Registry.run { Cart.new }", "define_method(:x) { Cart.new }", "-> { Cart.new }", "raise Cart",
     "Cart.include(Registry)", "Cart.prepend(Registry)", "Cart.extend(Registry)", "Cart.new.extend(Registry)", "Cart.instance_method(:put)", 
     "Cart.new.then(&Registry)", "Cart.new.instance_eval(code)", "Cart.class_eval(code)", "Class.new(Cart)", "ObjectSpace.each_object(Cart) { }",
     "Registry.add(Object.const_get(name))", "Registry.add(name.constantize)", "Object.constants"].each do |text|
      assert handed?(text), text
    end
  end

  def test_what_only_reads_or_compares_keeps_the_object
    ["Cart.new == other", "Cart.new.nil?", "assert_equal Cart.new, other", "cart = Cart.new.freeze\ncart.frozen?", "Cart.name", "row.is_a?(Cart)",
     "row => Cart", "case row\nwhen Cart then 1\nend", "Cart.new if ready", "[Cart.new].size", "describe(Cart) { }"].each do |text|
      refute handed?(text), "#{text}: #{cart(text)}"
    end
  end

  # What a method gives goes where the method is called, by its name, and
  # what a variable holds goes where the variable is read.
  def test_the_object_is_followed_through_methods_and_variables
    shop = ->(last) { "class Shop\n  def initialize = @cart = Cart.new\n  #{last}\n  private def cart = @cart\nend\n" }
    hidden = [["Shop", "cart"]]
    refute handed?(shop.("def add = cart.put(1)"), hidden: hidden)
    assert_includes cart(shop.("def add = Registry.add(cart)"), hidden: hidden), "add"
    assert_includes cart(shop.("def add = self.cart.own(1) { |own| Registry.add(own) }"), body: CART.sub("def put(item) = item", "def put(item) = item\n  def own(item) = yield(self)"), objects: %w[put own], hidden: hidden), "add"
    assert handed?(shop.("def add = Registry.add(@cart)"))
    assert_includes cart(shop.("def add = 1"), "class Shop\n  def pay = Registry.add(cart)\nend", hidden: hidden), "add"
    # A send by a computed name may run a private method.
    assert_includes cart(shop.("def add = 1"), "Registry.add(shop.send(name))", hidden: hidden), "add"
    refute handed?(shop.("def add = 1"), "shop.send(name)", hidden: hidden)
    refute handed?(shop.("def add = 1"), "Registry.add(Shop.send(name))", hidden: hidden)
    refute handed?(shop.("def add = 1"), "Registry.add(shop.public_send(name))", hidden: hidden)
    # A public method may be called by a library that holds the shop.
    assert handed?("class Shop\n  def cart = Cart.new\nend")
    assert handed?(shop.("def add = 1"), spelled: %w[cart])
    assert handed?(shop.("attr_reader :cart"), "Registry.add(shop.cart)")
    assert handed?("class Shop\n  CART = Cart.new\nend", "Registry.add(Shop::CART)")
    refute handed?("class Shop\n  CART = Cart.new\nend", "Shop::CART.put(1)")
    assert handed?("@a, @b = 1, Cart.new\nRegistry.add(@b)")
    refute handed?("class Shop\n  def initialize\n    @a, @b = 1, Cart.new\n  end\n  def x = Registry.add(@a)\nend")
  end

  # A class found by a computed name may be Cart.
  def test_a_class_that_a_text_looks_up_is_followed
    assert_includes held("name.constantize.pick(1)"), [1, "pick"]
    assert_includes held("name.constantize.new.put(1)"), [1, "put"]
    assert handed?("Registry.add(name.constantize.new)")
    # What another class calls on itself is no call on Cart.
    shelf = "class Shelf\n  def self.fill(id) = new(**id) && self.pick(id)\nend\n"
    assert_equal [[1, "fill"]], held("name.constantize.fill(1)", shelf)
  end

  # No class answers a name that neither the app nor any library gives one,
  # so such a call on a class that a name found raises, whatever class it is.
  def test_a_call_that_no_class_answers_reaches_nothing
    row = "Registry.add(row[0].constantize.instantiate(row[1]))"
    refute handed?(row)
    assert handed?(row, answered: nil)
    assert handed?(row, answered: %w[instantiate])
    assert handed?(row, answered: %w[method_missing])
    # A module answers for the class where a text, or the booted app, mixes it in.
    ["module Finders\n  def instantiate(row) = Registry.add(self)\nend", "module Finders\n  def method_missing(name) = Registry.add(self)\nend"].each do |finders|
      refute handed?(row, finders), finders
      assert handed?(row, finders, mixed: { "Cart" => Set["Finders"] }), finders
      ["Cart.extend(Finders)", "row.extend(Finders)", "Class.include(Finders)", "Cart.singleton_class.include(Finders)", "class Cart\n  class << self\n    include Finders\n  end\nend"].each { assert handed?(row, finders, _1), _1 }
    end
    # A macro may give Cart a method of a name that it takes. On another class, or on a value, it gives Cart none.
    ["class Cart\n  attribute :instantiate\nend", "class Cart\n  attribute(*[\"instantiate\"])\nend", "attribute :instantiate", "NAMES = %i[instantiate]", "Object.attribute(:instantiate)"].each { assert handed?(row, _1, spelled: %w[instantiate]), _1 }
    ["class Shop\n  attribute :instantiate\nend", "Shop.attribute(:instantiate)", "row.attribute(:instantiate)", "class Shop\n  def run = attribute(:instantiate)\nend"].each { refute handed?(row, _1, spelled: %w[instantiate]), _1 }
    refute handed?(row, "def Shop.instantiate(row) = Registry.add(self)")
    ["Finders = Module.new do\n  def instantiate(row) = Registry.add(self)\nend", "class Object\n  def instantiate(row) = Registry.add(self)\nend"].each { assert handed?(row, _1), _1 }
    refute handed?(row, "class Shop\n  def self.instantiate(row) = Registry.add(self)\n  class << self\n    def method_missing(name) = super\n  end\nend")
    # So does one on the class itself, unless a text may give it the method.
    given = "Registry.add(Cart.instantiate(row))"
    refute handed?(given)
    ["Cart.define_singleton_method(name) { self }", "Cart.define_singleton_method(:instantiate) { self }", "Cart.extend(Finders)", "Object.include(Finders)", "Object.send(:include, Finders)", "Cart.singleton_class.alias_method(new_name, :new)"].each { assert handed?(given, _1), _1 }
    assert handed?("found = row.constantize\nRegistry.add(found)\nfound.instantiate(row)")
  end

  # What a text shows of a name rules out the classes with another one.
  def test_a_name_that_a_text_shows_in_part
    ["Registry.add(\"\#{name}Controller\".constantize)", "Registry.add(Object.const_get(\"\#{name}::Shelf\"))", "Registry.add(\"Store::Items::\#{name}\".constantize)",
     "path = \"\#{name}Controller\"\nputs \"\#{path} runs\" unless SKIPPED.include?(path)\nRegistry.add(Object.const_get(path))"].each do |text|
      refute handed?(text), "#{text}: #{cart(text)}"
    end
    ["Registry.add(\"\#{name}Cart\".constantize)", "Registry.add(\"\#{name}art\".constantize)", "Registry.add(\"\#{name}::Cart\".constantize)", "Registry.add(\"Ca\#{name}\".constantize)", "Registry.add(\"::\#{name}\".constantize)",
     "Registry.add(\"Store::Items\#{name}\".constantize)\nmodule Store\n  Top = Cart\nend", "Registry.add(\"\#{name}Controller\".constantize)\nMainController = Cart", "Registry.add(\"\#{name}Controller\".constantize)\nMainController = Cart.new",
     "Registry.add(\"Store::Items::\#{name}\".constantize)\nmodule Store\n  Items = Shop\nend",
     "path = \"\#{name}Controller\"\npath = name if name\nRegistry.add(path.constantize)", "path = \"\#{name}Controller\"\npath.replace(name)\nRegistry.add(path.constantize)", "path = \"\#{name}Controller\"\nfix(path)\nRegistry.add(path.constantize)",
     "path = \"\#{name}Controller\"\nother = path\nRegistry.add(path.constantize)", "[name].each { |path| Registry.add(path.constantize) }\npath = \"\#{name}Controller\"",
     "path = \"\#{name}Controller\"\nbinding.local_variable_set(:path, name)\nRegistry.add(path.constantize)", "Registry.add(\"\#{name}Controller\".delete_suffix(\"Controller\").constantize)"].each do |text|
      assert handed?(text), text
    end
  end

  def test_a_path_that_a_text_shows_in_part
    held = lambda do |name, *texts, **given|
      handed?("Registry.add(\"Store::Items::#{'#{name}'}\".constantize)", *texts, body: "module #{name.split("::")[0...-1].join("::")}\n#{CART}end\n", names: [name], **given)
    end
    refute held.("Shop::Cart")
    refute held.("Items::Cart")
    assert held.("Store::Items::Cart")
    assert held.("Main::Store::Items::Cart")
    assert held.("Store::Items::Small::Cart")
    assert held.("Shop::Cart", above: %w[Shop])
    assert held.("Shop::Cart", "Store::Items.include(Shop)")
    ["class Store::Items < Shop\nend", "Store.const_set(:Items, Object.const_get(:Shop))", "register(Shop)", "TOP = Shop", "module Shop\n  register(self)\nend", "module Shop\n  def self.included(base) = base.include(self)\nend"].each { assert held.("Shop::Cart", _1), _1 }
    refute held.("Shop::Cart", "Shop::Cart.new\nmodule Shop\n  def self.total = 1\n  class << self; end\nend")
  end

  # Another name of the class, and what hands out more than the text says.
  def test_a_text_that_may_reach_more_than_it_names
    assert_includes held("Object::Cart.new.put(1)"), [1, "put"]
    shelf = "class Shelf\n  class Cart\n    def put(item) = item\n  end\nend\n"
    refute_includes held("Shelf::Cart.new.put(1)", shelf), [1, "put"]
    ["Object.subclasses.first.new", "row.class.descendants", "TracePoint.new(:call) { }", "eval(code)", "eval(\"Cart.new\")", "work.binding", "error.receiver",
     "Cart.new.method(:put).owner", "keep = Cart.new.method(:put)"].each { |text| assert handed?(text), text }
    refute handed?("ApplicationRecord.descendants.each { }\nregister(&Cart.new.method(:put))\nmodule_eval(\"def total = 1\")")
    assert handed?("alias $two $one\n$one = Cart.new")
  end

  # The objects of a class made with a block have defs that no class shows.
  def test_a_class_made_with_a_block_is_not_kept
    ["Struct.new(:id)", "Data.define(:id)", "Class.new"].each do |made|
      assert handed?(body: "Cart = #{made} do\n  def put(item) = Registry.add(self)\nend\n"), made
    end
    assert handed?(body: "class Cart < Struct.new(:id) { def put(item) = Registry.add(self) }\nend\n")
    refute handed?(body: "class Cart < Struct.new(:id)\n  def put(item) = item\nend\n")
  end

  # A second name runs the method with no call that spells it.
  def test_a_method_with_a_second_name
    ["alias add put", "alias_method :add, :put", "delegate :put, to: :class"].each do |line|
      assert_includes cart("total = 1", body: CART.sub("def put", "#{line}\n  def put")).named, "put", line
    end
    assert_includes cart("class Shop\n  def_delegator :@cart, :put\nend\n").named, "put"
    refute_includes cart("total = 1").named, "put"
  end

  # Another body may answer than the def that a text shows.
  def test_a_value_goes_only_to_a_def_that_surely_answers
    shop = "class Shop\n  def self.take(cart) = 1\n  def go = keep(Cart.new)\n  def keep(cart) = 1\nend\n"
    refute handed?(shop, "Shop.take(Cart.new)")
    assert handed?(shop, "class Mall < Shop\n  def keep(cart) = Registry.add(cart)\nend\n", above: ["Shop"])
    assert handed?(shop, "class Shop\n  prepend Loud\nend\nmodule Loud\n  def keep(cart) = Registry.add(cart)\nend\n")
    assert handed?(shop, "Shop.take(Cart.new)\nShop.singleton_class.prepend(Loud)\nmodule Loud\n  def take(cart) = Registry.add(cart)\nend\n")
    assert handed?(shop, "Shop.take(Cart.new)\ndef Shop.take(cart) = 1\n")
    assert handed?(shop, "Shop.take(Cart.new)\nShop.define_singleton_method(:take) { |cart| Registry.add(cart) }")
  end

  # A macro of a test or an iterator keeps what it is given to itself only
  # where the app has no method of the name that may answer.
  def test_a_name_that_the_app_gives_a_method_too
    setup = "class CartTest\n  setup { Cart.new }\nend\n"
    refute handed?(setup)
    refute handed?(setup, "class ShopTest\n  def setup = 1\nend\n")
    assert handed?(setup, "class ShopTest\n  def self.setup = Registry.add(yield)\nend\n")
    assert handed?("describe(Cart) { }", "def describe(cart) = Registry.add(cart)")
    refute handed?("Cart.new.blank?", "class Shop\n  def blank? = true\nend\n")
    assert handed?("Cart.new.blank?", "class Object\n  def blank? = Registry.add(self)\nend\n")
  end

  # What `||=`, a removal, and a get by name give is what the variable held.
  def test_a_variable_that_is_read_another_way
    ["(@cart ||= nil).put(1)", "remove_instance_variable(:@cart).put(1)", "instance_variable_get(:@cart).put(1)"].each do |line|
      assert_includes held("@cart = Cart.new\n#{line}"), [2, "put"], line
    end
    assert_includes held("@@cart = Cart.new\nShop.class_variable_get(:@@cart).put(1)"), [2, "put"]
  end

  # The constant of a case may be no class of Ruby's kind.
  def test_a_case_hands_its_value_to_what_it_names
    refute handed?("case Cart.new\nwhen Shop then 1\nend")
    assert handed?("TAKES = ->(cart) { Registry.add(cart) }\ncase Cart.new\nwhen TAKES then 1\nend")
    assert handed?("case Cart.new\nwhen Shop then 1\nend", "class Shop\n  def self.===(cart) = Registry.add(cart)\nend")
    assert handed?("TAKES = ->(cart) { Registry.add(cart) }\nCart.new in TAKES")
  end

  def test_the_elements_of_a_list_are_followed
    refute handed?("carts = [Cart.new, Cart.new]\ncarts.each { |cart| cart.put(1) }")
    assert handed?("carts = [Cart.new, Cart.new]\ncarts.each { |cart| Registry.add(cart) }")
    assert handed?("carts = [Cart.new]\nRegistry.add(carts.first)")
    assert handed?("carts = [Cart.new]\nRegistry.add(carts)")
    assert handed?("carts = [Cart.new]\ncarts.to_json")
    assert handed?("carts = [Cart.new]\ncarts.sort")
  end

  # An object hands itself out in its own methods too.
  def test_self_is_followed
    own = ->(line, *texts) { cart("Cart.new.own(1)", *texts, body: "class Cart\n  def put(item) = item\n  def self.pick(id) = id\n  def own(item)\n    #{line}\n  end\nend\n", objects: %w[put own]) }
    ["put(item)", "Registry.run { put(1) }", "item == self", "return self if item", 'Registry.add("#{self}")', "@x = self\n@x.put(1)"].each do |line|
      assert_kind_of Sigfactory::UnsharedObjects::Kept, own.(line), line
    end
    ["Registry.add(self)", "item.call(self)", "Registry.add(binding)", "Registry.run { self }", "instance_eval(item)", "send(item, 1)", "to_enum(:put)", "eval(item)",
     "extend Registry", "raise self", "tap { |cart| Registry.add(cart) }", "@x = self\nRegistry.add(@x)"].each do |line|
      assert_kind_of String, own.(line), line
    end
    assert_includes own.("self", "Registry.add(Cart.new.own(1))"), "add"
    # The app's own `==` may keep what it is given.
    assert_kind_of String, own.("item == self", "class Item\n  def ==(other) = Registry.add(other)\nend")
    assert_includes own.("Registry.run { put(1) }").calls, ["cart.rb", 5, "put"]
  end

  # The body of a class may hand the class to a macro or a module.
  def test_what_the_body_of_a_class_calls
    body = ->(line) { "class Cart\n  #{line}\n  def put(item) = item\n  def self.pick(id) = id\nend\n" }
    ["attr_reader :total", "private", "LIMIT = 3", "include Comparable"].each { refute handed?(body: body.(_1)), _1 }
    ["include Registry", "extend Registry", "register", "register self", "Registry.add(self)", "class << self; include Registry; end"].each { assert handed?(body: body.(_1)), _1 }
  end

  # What no one can read as Ruby hands the class out where it names it.
  def test_a_text_that_is_no_ruby
    assert handed?({ "bin/run" => "def (Cart" })
    assert handed?({ "a.rb" => "Cart \xFF" })
    refute handed?({ "a.png" => "Cart \xFF <%" })
    assert handed?({ "config/jobs.yml" => "class: Cart\n" })
    assert handed?({ "config/recurring.yml" => "cart:\n  command: \"Cart.new(:odd)\"\n  schedule: every hour\n" })
    assert handed?({ ".github/workflows/cart.yml" => "jobs:\n  a:\n    steps:\n      - run: bin/rails runner 'Cart.new(:odd)'\n" })
    refute handed?({ "README.md" => "class: Cart\n" })
    assert handed?({ "page.html.erb" => "<%= Registry.add(Cart.new) %>" })
  end

  # Comparable calls <=> with what `>` was given.
  def test_the_methods_that_a_mixin_of_ruby_calls_are_not_settled
    body = "class Cart\n  include Comparable\n  def <=>(other) = 0\nend\n"
    found = cart("Cart.new > 1", body: body, objects: %w[<=>], classes: [])
    assert found.is_a?(String) || found.named.include?("<=>"), found.inspect
  end

  # An exception is held by whoever rescues it, so only the class is kept.
  def test_an_exception_keeps_its_class_methods_alone
    body = "class Cart < StandardError\n  def self.pick(id) = new(id)\n  def put(item) = item\nend\n"
    thrown = ->(*texts) { cart(*texts, body: body, thrown: true) }
    found = thrown.("raise Cart.pick(2)\n", "begin\n  run\nrescue Cart => error\n  Registry.add(error)\nend", "raise Cart, \"empty\"", "class Shop\n  rescue_from Cart do |error| Registry.add(error) end\nend",
                    "FAULTS = [Cart, Shop]\nbegin\n  run\nrescue *FAULTS\nend", "assert_raises(Cart) { run }")
    refute_kind_of String, found
    refute found.objects
    assert_includes found.calls, ["0.rb", 1, "pick"]
    ["Registry.add(Cart)", "rescue_from(name)\nRegistry.add(name.constantize)", "begin\n  run\nrescue => error\n  Registry.add(error.class)\nend", "found = error.class\nRegistry.add(found)", "Registry.add(error.singleton_class)",
     "Registry.add(Exception.subclasses)", "names.map(&:class).each { Registry.add(_1) }", "Registry.add(error.method(:put).owner)"].each { assert_kind_of String, thrown.(_1), _1 }
    refute_kind_of String, thrown.("begin\n  run\nrescue => error\n  puts error.class.name\nend")
    # A name that a value holds may be `class`, so a call of the method on what no text shows counts.
    ["error.public_send(name).pick(3)", "errors.map(&name).first.pick(3)", "error.try(name).pick(3)"].each { assert_includes thrown.(_1).calls, ["0.rb", 1, "pick"], _1 }
    ["error.public_send(name, 3)", "error.send(*names)", "error.method(name).call(3)"].each { assert_includes thrown.(_1).named, "pick", _1 }
    refute_includes thrown.("Shop.pick(3)\nShop.public_send(name, 3)").calls, ["0.rb", 1, "pick"]
  end

  # A rest holds what the calls hand it, as a list.
  def test_a_rest_parameter_holds_a_list_of_the_values
    ["class Shop\n  def self.fill(*carts)\n    carts.each { |cart| cart.put(1) }\n    nil\n  end\nend\nShop.fill(Cart.new, Cart.new)",
     "class Shop\n  def self.fill(*carts) = carts.reduce(1) { |sum, cart| cart.put(sum) }\nend\nShop.fill(Cart.new)"].each { |text| assert_includes held(text).map(&:last), "put", text }
    ["class Shop\n  def self.fill(*carts) = Registry.add(carts)\nend\nShop.fill(Cart.new)", "class Shop\n  def self.fill(*carts) = Registry.add(*carts)\nend\nShop.fill(Cart.new)",
     "class Shop\n  def self.fill(*carts) = carts.each { |cart| Registry.add(cart) }\nend\nShop.fill(Cart.new)", "class Shop\n  def self.fill(*carts) = Registry.add(carts.reduce { |one, two| two })\nend\nShop.fill(Cart.new)",
     "class Shop\n  def self.fill(*) = Registry.add(*)\nend\nShop.fill(Cart.new)"].each { assert handed?(_1), _1 }
  end

  # A def or a body in a def is given to the object that the text around it holds.
  def test_a_def_on_a_local_hands_the_object_out
    ["cart = Cart.new\ndef cart.go = Registry.add(self)\ncart.go", "cart = Cart.new\nclass << cart\n  def go = Registry.add(self)\nend\ncart.go"].each { assert handed?(_1), _1 }
  end

  # The name alone finds a class in a module where Ruby looks there: in a body
  # that the text opens around it, or that a text may mix the module into.
  def test_a_constant_that_a_part_of_the_path_names
    body = "module Trade\n  class Cart\n    def put(item) = item\n  end\nend\n"
    shop = "class Shop\n  def go = Registry.add(Cart.new)\nend\n"
    look = ->(*texts) { handed?(*texts, body: body, names: ["Trade::Cart"], mixed: { "Shop" => Set.new, "Trade::Cart" => Set.new }) }
    refute look.(shop)
    ["Shop.include(Trade)", "Shop.send(:include, Trade)", "Object.include(Trade)", "module Mix\n  included { include Trade }\nend", "module Mix\n  def self.included(base) = base.include(Trade)\nend"].each { assert look.(shop, _1), _1 }
    assert look.("module Trade\n  class Shop\n    def go = Registry.add(Cart.new)\n  end\nend")
    refute look.("Registry.add(Other::Cart.new)")
    assert look.("Other = Trade\nRegistry.add(Other::Cart.new)")
    assert look.("Object.const_set(:Other, Trade)\nRegistry.add(Other::Cart.new)")
  end

  # A string in front of a string is no module.
  # Each hands the object on in a way that the text does not spell as a call.
  def test_the_ways_that_no_call_shows
    ["Cart.new.then.each { |cart| Registry.add(cart) }", "[Cart.new].find.each { |cart| Registry.add(cart) }", "[Cart.new].detect.next", "[Cart.new].partition { |cart| cart }",
     "Enumerator.new { |y| Registry.add(y.yield(1)) }.each { Cart.new }", "def go = enum_for(:walk).each { Cart.new }",
     "class Shop\n  def go = run { |i, cart| cart }\n  private def run = yield([1, Cart.new])\nend",
     "class Shop\n  def go = run { Cart.new }\n  def run(...) = other(...)\nend", "class Shop\n  def go = run { Cart.new }\n  def run = super\nend", "class Shop\n  def go = run { Cart.new }\n  def run = super()\nend",
     "class Shop\n  def go = walk { |cart| cart }\n  private def walk\n    return to_enum(__method__) unless block_given?\n    yield Cart.new\n  end\nend",
     "class Till\n  def self.take(cart) = cart\nend\nclass Shop\n  Till = Other\n  def go = Till.take(Cart.new)\nend",
     "class Shop\n  def go = Table.draw { cell(Cart.new) }\n  def cell(cart) = cart\nend",
     *["class << Till\n  def take(cart) = 1\nend", "Till.class_eval do\n  def self.take(cart) = 1\nend", "refine Till.singleton_class do\n  def take(cart) = 1\nend", "included do\n  def take(cart) = 1\nend"]
       .map { "class Till\n  def self.take(cart) = cart\nend\nTill.take(Cart.new)\n#{_1}" },
     "class Line\n  def ==(other) = other.put(1)\nend\nline != Cart.new", "class Line\n  def ==(other) = other.put(1)\nend\nassert_equal line, Cart.new",
     "Module.nesting.last", "self.class.module_parent", "self.class.module_parents", "ObjectSpace._id2ref(1)", "YAML.unsafe_load(\"--- !ruby/object:Cart {}\n\")",
     "class Order\n  composed_of :cart\nend"].each do |text|
      assert handed?(text), text
    end
    assert handed?({ "config/cart.yml" => "item: !ruby/object:Cart {}\n" })
    assert handed?("validates :title, cart: true", names: ["CartValidator"], body: CART.sub("Cart", "CartValidator"))
    refute handed?("class Shop\n  def go = run { Cart.new }\n  def run = yield.put(1)\nend"), "a block that the def yields to is read"
    refute handed?("class Shop\n  private :cart\n  def go(cart: 1) = cart\nend"), "a label is no class"
  end

  # An operator that writes, a send, and a block made of a name call a method
  # with no call that spells it. On a value that the text shows they say
  # nothing.
  def test_the_names_that_are_called_on_a_value_nobody_shows
    named = ->(*texts, **options) { cart("Cart.new", *texts, **options).named.to_a }
    plus = { body: CART.sub("put", "+"), objects: %w[+] }
    ["total += 1", "@total += 1", "@@total += 1", "$total += 1", "shop.total += 1", "shop[1] += 1"].each { assert_equal %w[+], named.(_1, **plus), _1 }
    assert_equal [], named.("total -= 1", **plus)
    ["x.public_send(:put, 1)", "x.try(\"put\", 1)", "x.method(:put)", "xs.inject(&:put)", "xs.reduce(:put)", "xs.each(&:put)"].each { assert_equal %w[put], named.(_1), _1 }
    ["Till.public_send(:put, 1)", "x.send(:other, :put)", "attr_reader :put"].each { assert_equal [], named.(_1), _1 }
  end

  def test_the_calls_on_a_value_that_nobody_shows
    maybe = ->(*texts) { cart("Cart.new", *texts).maybe.map { |path, line, name| [path, line, name] } }
    assert_equal [["1.rb", 1, "put"]], maybe.("x.put(1)")
    assert_equal [], maybe.("Till.put(1)")
    assert_equal [], maybe.("cart = Cart.new\ncart.put(1)")
    assert_equal [], maybe.("class Till\n  def go = put(1)\nend")
    # A block may run on it only where some text runs one on a value like it.
    assert_equal [], maybe.("draw { put 1 }")
    assert_equal [["1.rb", 1, "put"]], maybe.("draw { put 1 }", "x.instance_exec(&block)")
    assert_equal [], maybe.("draw { put 1 }", "Till.class_eval { }")
    assert_equal [], maybe.("draw { put 1 }", "x.define_singleton_method(:go) { 1 }")
    assert_equal [["1.rb", 1, "put"]], maybe.("x.instance_eval { put 1 }")
    assert_equal [["1.rb", 1, "put"]], maybe.("x.instance_eval { 1.times { put 1 } }")
    assert_equal [], maybe.("draw { put 1 }", "class Till\n  %i[a b].each { |name| define_method(name) { 1 } }\nend")
    assert_equal [["1.rb", 2, "put"]], cart("Cart.new", "module Extra\n  def go = put(1)\nend", "x.extend(Extra)").maybe.to_a
  end

  # A constant may hold an object, be another name of a class, or name one
  # below it, and `module_function` puts a method on the module.
  def test_a_method_that_is_called_through_a_constant
    ["class Maker\n  def make = Cart.new\nend\nclass Shop\n  MAKER = Maker.new\n  def go = Registry.add(MAKER.make)\nend",
     "class Maker\n  def self.make = Cart.new\nend\nclass Shop\n  M2 = Maker\n  def go = Registry.add(M2.make)\nend",
     "class Maker\n  def self.make = Cart.new\nend\nclass Below < Maker\nend\nRegistry.add(Below.make)",
     "module Maker\n  module_function\n\n  def make = Cart.new\nend\nRegistry.add(Maker.make)"].each do |text|
      assert_includes cart(text, hidden: [%w[Maker make]], mixed: { "Below" => Set["Maker"], "Maker" => Set[] }), "passes it to add", text
    end
    assert_includes cart("A = B = Cart.new\nRegistry.add(A)"), "passes it to add"
  end

  def test_a_spec_that_names_the_class_it_describes
    assert_includes held("RSpec.describe Cart do\n  it { described_class.new.put(1) }\nend"), [2, "put"]
    assert handed?("RSpec.describe Cart do\n  it { Registry.add(described_class) }\nend")
  end

  # `demodulize` leaves a word, which `const_get` looks up in what it is
  # called on.
  def test_a_word_that_is_looked_up_in_a_module
    inner = { names: ["Shop::Cart"], body: "module Shop\n  #{CART.gsub("\n", "\n  ").strip}\nend\n" }
    assert_includes held("Shop.const_get(name.demodulize).new.put(1)", **inner), [1, "put"]
    refute_includes held("name.demodulize.constantize.new.put(1)", **inner), [1, "put"]
  end

  def test_a_string_that_goes_in_front_of_another_is_no_module
    refute handed?("path.prepend(\"/\")\nCart.new.put(1)")
    assert handed?("Cart.prepend(Registry)")
  end

  # A library may do with the class what no text shows, so each way to find
  # one gives everything up, whatever is done with it then.
  def test_the_ways_to_a_class_that_another_form_than_a_call_spells
    ["names.map(&:constantize)", "name.try(:safe_constantize)", "name.then(&Object.method(:const_get))", "Object.public_send(:const_get, name)", "ActiveSupport::Inflector.public_send(\"constantize\", name)",
     "class String\n  alias_method :to_k, :constantize\nend", "class String\n  alias to_k constantize\nend", "Registry.add(Order.polymorphic_class_for(name))", "Registry.add(Order.sti_class_for(name))",
     "list.flat_map(&:subclasses)", "list.map(&:class).map(&:superclass)", "taker.class.superclass", "list.map(&:module_parent)", "[error].map(&:receiver)", "error.public_send(:receiver)", "Kernel.public_send(:eval, name)",
     "Rails.autoloaders.main.on_load { |path, value, _| FOUND << value }", "Rails.autoloaders.main.on_load(\"Cart\", &block)", "Rails.autoloaders.main.on_load(:any, &block)", "ERB.new(text).result",
     "Marshal.load(bytes)", "YAML.unsafe_load(text)", "Oj.load(text)", "YAML.load(text, permitted_classes: names)"].each do |text|
      assert handed?("Cart.new.put(1)", text), text
    end
  end

  def test_what_only_looks_like_one_of_them
    ["row = { receiver: 1, superclass: 2 }", "Rails.autoloaders.main.on_load(\"Order\") { |order| order.include Priced }", "row[:nesting]", "ActiveSupport.on_load(:active_record) { |base| base.include Priced }", "YAML.safe_load(text)", "YAML.load_file(\"config/x.yml\")", "ERB::Util.h(text)", "Order.superclass",
     "list.map(&:classify)"].each do |text|
      refute handed?("Cart.new.put(1)", text), text
    end
  end

  # Ruby hands these the class, or the object, with no call in sight.
  def test_the_hooks_that_ruby_runs
    ["class Upper\n  def self.inherited(below)\n    super\n    (@@seen ||= []) << below\n  end\nend", "module Noted\n  def inherited(below) = SEEN << below\nend\nClass.prepend(Noted)", "class Upper\n  class << self\n    def inherited(*) = super\n  end\nend",
     "Upper.define_singleton_method(:inherited) { |below| SEEN << below }", "class Object\n  def initialize = SEEN << self\nend", "module Noted\n  def initialize(*) = (super(); SEEN << self)\nend\nObject.prepend(Noted)",
     "module Noted\n  def new(*) = super.tap { SEEN << _1 }\nend\nClass.prepend(Noted)"].each do |text|
      assert handed?("Cart.new.put(1)", text), text
    end
    refute handed?("Cart.new.put(1)", "class Upper\n  def self.inherited(below) = below.name\nend\nmodule Noted\n  def initialize(size) = @size = size\nend\nOrder.include(Noted)")
  end

  def named(*texts, **) = cart("Cart.new.put(1)", *texts, **).named.to_a.sort

  # The way to the value need not show, so such a send counts wherever it is.
  def test_a_send_by_a_name_that_a_value_gives
    ["box.public_send(*row)", "box.public_send(name, :odd)", "box.send(name, 1)", "box.try(name, 1)", "box.method(name).call(1)", "[[box, 1]].each(&:public_send)", "box.public_send(:public_send, *row)", "class Object\n  alias run public_send\nend"].each do |text|
      assert_equal %w[pick put], named(text) & %w[pick put], text
    end
    ["box.public_send(name)", "box.try(name)", "box.public_send(:other, 1)", "order = Order\nOrder.public_send(name, 1)", "row = { send: 1 }", "click_on \"send\""].each { |text| assert_empty named(text), text }
    assert_equal %w[put], named("\nbox.public_send(name, 1)", settled: { ["1.rb", 2] => %w[put other] })
  end

  def test_built_in_map_follows_array_range_hash_and_stops_on_overrides
    ["%w[a b].map { Cart.new }", "(1..3).map { Cart.new }", "{ a: 1 }.map { Cart.new }",
     "%w[a b].freeze.map { Cart.new }", "ITEMS = %w[a b].freeze\nITEMS.map { Cart.new }",
     "Array([1]).filter_map { |e| e }.map { Cart.new }.freeze",
     "Array([1]).select { |e| e }.map { Cart.new }",
     "Array([1]).map { Cart.new }",
     "%w[a b].filter_map { Cart.new }",
     "class Route\n  def map = 1\nend\n%w[a b].map { Cart.new }",
     "module ListSentence\n  def to_list_line = join(', ')\nend\nArray.include ListSentence\n%w[a b].map { Cart.new }",
     "module BlankErrors\n  def blank_for(base) = new(base)\nend\nActiveModel::Errors.singleton_class.prepend BlankErrors\n%w[a b].map { Cart.new }",
     "obj.public_send(:map)\n%w[a b].map { Cart.new }",
     "list = %w[a b].map { Cart.new }\nlist.each { |c| c.put(1) }"].each do |text|
      refute handed?(text), "#{text}: #{cart(text)}"
    end

    ["Registry.add(%w[a b].map { Cart.new })",
     "%w[a b].map { Cart.new.tap { |c| Registry.add(c) } }",
     "%w[a b].map { [Cart.new] }",
     "%w[a b].map(:arg) { Cart.new }",
     # Unfrozen constants (extend via qualified name, local, helper, or tap).
     "KINDS = %w[egg]\nKINDS.map { Cart.new }",
     "class Holder\n  KINDS = %w[egg]\nend\nHolder::KINDS.extend(Loud)\nHolder::KINDS.map { Cart.new }",
     "class Holder\n  KINDS = %w[egg]\nend\nkinds = Holder::KINDS\nkinds.extend(Loud)\nHolder::KINDS.map { Cart.new }",
     "class Holder\n  KINDS = %w[egg]\n  def self.kinds = KINDS\nend\nHolder.kinds.extend(Loud)\nHolder::KINDS.map { Cart.new }",
     "KINDS = %w[egg]\nKINDS.tap { |k| k.extend(Loud) }\nKINDS.map { Cart.new }",
     # Rewriting Array via local, array iteration, helper, class_eval, or alias.
     "module Loud\n  def map(&b) = super\nend\nkind = Array\nkind.prepend(Loud)\n%w[a b].map { Cart.new }",
     "module Loud\n  def map(&b) = super\nend\n[Array, Hash].each { |k| k.prepend(Loud) }\n%w[a b].map { Cart.new }",
     "module Loud\n  def map(&b) = super\nend\nclass Patch\n  def self.go(k) = k.prepend(Loud)\nend\nPatch.go(Array)\n%w[a b].map { Cart.new }",
     "module Loud\n  def map(&b) = super\nend\ndef run\n  Array.class_eval { prepend Loud }\nend\n%w[a b].map { Cart.new }",
     "List = Array\nclass List\n  def map(&b) = super\nend\n%w[a b].map { Cart.new }",
     # Array subclass overriding filter_map or map defeats Array(x).
     "class OddArray < Array\n  def filter_map(&b) = super\nend\nArray(x).filter_map { |e| e }.map { Cart.new }",
     "class OddArray < Array\n  def map(&b) = super\nend\nArray(x).map { Cart.new }",
     "class OddArray < Object::Array\n  def map(&b) = super\nend\nArray(x).map { Cart.new }",
     "class OddArray < (Array)\n  def map(&b) = super\nend\nArray(x).map { Cart.new }",
     "def Array(_x) = FakeList.new\nArray(x).map { Cart.new }",
     "class Object::Array\n  def map = Registry.add(yield(1))\nend\n%w[a b].map { Cart.new }",
     "module Loud\n  def map = Registry.add(yield(1))\n  prepend_features Array\nend\n%w[a b].map { Cart.new }",
     "class Array\n  undef map\nend\n%w[a b].map { Cart.new }",
     "class Array\n  m = :map\n  undef_method m\nend\n%w[a b].map { Cart.new }",
     "Array.class_eval(&blk)\n%w[a b].map { Cart.new }",
     "class Other\n  KINDS = ['egg'].freeze\nend\nclass KINDS\n  def self.map = Registry.add(yield('egg'))\nend\nKINDS.map { Cart.new }",
     "KINDS = ['egg'].freeze\nremove_const :KINDS\nKINDS.map { Cart.new }",
     "class Array\n  def map\n    Registry.add(yield(1))\n  end\nend\n%w[a b].map { Cart.new }",
     "class Range\n  def each\n    Registry.add(yield(1))\n  end\nend\n(1..3).map { Cart.new }",
     "class Hash\n  def each\n    Registry.add(yield([:a, 1]))\n  end\nend\n{ a: 1 }.map { Cart.new }",
     "Array.redefine_method(:map) { Registry.add(yield(1)) }\n%w[a b].map { Cart.new }",
     "Array.public_send(:define_method, :map) { Registry.add(yield(1)) }\n%w[a b].map { Cart.new }",
     "target = Array\nm = :define_method\ndyn = \"m\" + \"ap\"\ntarget.public_send(m, dyn) { Registry.add(yield(1)) }\n%w[a b].map { Cart.new }",
     "class Module\n  alias my_dm define_method\nend\nArray.my_dm(:map) { Registry.add(yield(1)) }\n%w[a b].map { Cart.new }",
     "Module.alias_method(:my_dm, mod_name)\n%w[a b].map { Cart.new }",
     "Array.prepend(OtherMod)\n%w[a b].map { Cart.new }",
     "module App\n  ITEMS = [1]\nend\nOther::ITEMS.map { Cart.new }",
     "ITEMS = [1]\nObject.public_send(:const_set, :ITEMS, other)\nITEMS.map { Cart.new }",
     "ITEMS = [1]\nITEMS.extend(OtherMod)\nITEMS.map { Cart.new }",
     "eval(\"1\")\n%w[a b].map { Cart.new }"].each do |text|
      assert handed?(text), text
    end
  end
end
