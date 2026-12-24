# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/asked_methods"

# Which method objects of a computed name reach no place that may call them
# with a name, and what the readers get in their place.
class AskedMethodsTest < Minitest::Test
  def test_a_method_object_that_is_only_asked_is_none
    assert_equal "order.______(name).owner == Order", plain("order.method(name).owner == Order")
    assert_equal "Order._______________(name).arity.zero?", plain("Order.instance_method(name).arity.zero?")
    ["order.method(:total).owner", "order.method(name)", "order.method(name).unbind", "order.method(name).to_proc", "order.method(name).owner(1)", "order.method(*name).owner",
     "order.method(name).receiver", "order.method(name).super_method", "Order.instance_method(name).bind(order)", "request.method.to_s", "order.method(name) { 1 }.name", "order.method name"].each { |text| assert_equal text, plain(text) }
  end

  def test_a_method_object_that_is_called_at_once_is_a_send
    assert_equal "order.send(name, 1, by: 2)", plain("order.method(name).call(1, by: 2)")
    assert_equal "order.public_send(name)", plain("order.public_method(name).call")
    assert_equal "send(name, 1) { 2 }", plain("method(name).(1) { 2 }")
    assert_equal "send(name\n)", plain("method(name)\n  .call()")
    assert_equal "send(name, &by)", plain("method(name).call(&by)")
    ["order.method(name)&.call(1)", "order.method(name).call 1", "Order.instance_method(name).call(1)", "order.method(name)[1]"].each { |text| assert_equal text, plain(text) }
    # The text before it may hold more bytes than characters.
    assert_equal "puts \"注文\"; order.send(name, 1)", plain("puts \"注文\"; order.method(name).call(1)")
  end

  # Ruby is the judge: each line that changes raises before the code runs.
  def test_an_eval_with_no_place_for_a_binding_runs_nothing
    ["store.eval(code, [key])", "store.eval(code, [key], [1])", "store.eval(code, keys: [key])", "store.eval(code, { keys: [key] })", "store.eval(code, **given, keys: 1)"].each do |text|
      assert_equal text.sub("eval", "____"), plain(text)
      [Kernel, binding].each do |store|
        ran = []
        code, key, given = "ran << 1", "k", {}
        here = store == Kernel ? "Kernel" : "binding"
        assert_raises(TypeError, ArgumentError) { binding.eval(text.sub("store", here)) }
        assert_empty ran
        assert_equal ["ran << 1", "k", {}], [code, key, given]
      end
    end
    ["store.eval(code)", "store.eval(code, given)", "store.eval(code, **given)", "store.eval(*code, [key])", "store.eval(code, nil, \"a.rb\")"].each { |text| assert_equal text, plain(text) }
  end

  def test_a_text_that_gives_the_name_a_body_leaves_them_all
    text = "order.method(name).owner"
    ["def method(name) = name", "def self.method(*all) = all", "def eval(code, keys) = keys", "define_method(:method) { |name| name }", "alias method size", "alias_method :instance_method, :size", "delegate :method, to: :order", "def_delegator :@order, :public_method"].each do |own|
      assert_equal text, plain(text, own), own
    end
    ["def method = 1", "params.permit(:method)", "def methods(name) = name", "{ method: 1 }"].each { |own| refute_equal text, plain(text, own), own }
  end

  # Ruby gives the same callable for both, so the two texts run alike.
  def test_the_block_of_lambda_under_the_key_of_a_handler
    { "f(with: lambda { 1 })" => "f(with: -> { 1 })", "f(with: lambda do 1 end)" => "f(with: -> do 1 end)", "f with: lambda { |a, b = 2| [a, b] }" => "f with: ->(a, b = 2) { [a, b] }",
      "f(with: lambda {\n  1\n})" => "f(with: -> {\n  1\n})", "f(:before_add => lambda { |a; b| a })" => "f(:before_add => ->(a; b) { a })", "f(with: lambda { it })" => "f(with: -> { it })", "f(with: lambda { _1 })" => "f(with: -> { _1 })" }.each do |text, out|
      assert_equal out, plain(text)
      made = [text, out].map { |each| eval("def f(options) = options.values.first\n#{each}") }
      assert_equal [true, true], made.map(&:lambda?), text
      assert_equal(*made.map(&:arity), text)
      given = made.first.arity.zero? ? [] : [7]
      assert_equal(*made.map { _1.call(*given) }, text)
    end
    ["f(with: lambda(&name))", "f(with: kit.lambda { 1 })", "f(size: lambda { 1 })", "f(with: proc { 1 })", "f(with: lambda { |a,\n b| 1 })", "f(with: lambda { 1 }.call)"].each { |text| assert_equal text, plain(text) }
    text = "f(with: lambda { 1 })"
    ["def lambda = :title", "def self.lambda(&by) = by", "alias lambda title", "alias_method :lambda, :title", "define_method(\"lambda\") { :title }", "let(:lambda) { 1 }"].each { |own| assert_equal text, plain(text, own), own }
  end

  private

  def plain(text, other = "")
    texts = { "a.rb" => text, "b.rb" => other }
    Sigfactory::AskedMethods.new(texts).plain(texts).fetch("a.rb")
  end
end
