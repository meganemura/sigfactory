# frozen_string_literal: true

require_relative "test_helper"

class KeptObjectsTest < Minitest::Test
  CART = "class Cart\n  def put(item) = item\n  def self.pick(id) = id\nend\n"

  # What the texts do with Cart: the lines that may run a method of it, or
  # the reason it is not kept.
  def cart(*texts, spelled: [], hidden: [], above: [], body: CART, objects: %w[put], classes: %w[pick])
    all = { "cart.rb" => body }
    texts.each_with_index { |text, at| text.is_a?(Hash) ? all.merge!(text) : all["#{at}.rb"] = text }
    family = Sigfactory::KeptObjects::Family.new(names: ["Cart"], objects: objects.to_set, classes: classes.to_set, module: body.start_with?("module"))
    kept, lost = Sigfactory::KeptObjects.new(all, spelled.to_set, hidden.to_set, above.to_set).of([family])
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
    assert handed?("name.constantize.new.put(1)")
    # What another class calls on itself is no call on Cart.
    shelf = "class Shelf\n  def self.fill(id) = new(**id) && self.pick(id)\nend\n"
    assert_equal [[1, "fill"]], held("name.constantize.fill(1)", shelf)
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
      assert_kind_of Sigfactory::KeptObjects::Kept, own.(line), line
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
    refute handed?({ "README.md" => "class: Cart\n" })
    assert handed?({ "page.html.erb" => "<%= Registry.add(Cart.new) %>" })
  end

  # Comparable calls <=> with what `>` was given.
  def test_the_methods_that_a_mixin_of_ruby_calls_are_not_settled
    body = "class Cart\n  include Comparable\n  def <=>(other) = 0\nend\n"
    found = cart("Cart.new > 1", body: body, objects: %w[<=>], classes: [])
    assert found.is_a?(String) || found.named.include?("<=>"), found.inspect
  end
end
