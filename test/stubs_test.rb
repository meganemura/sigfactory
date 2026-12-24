# frozen_string_literal: true

require_relative "test_helper"

# What a test's stubs put another body in place of.
class StubsTest < Minitest::Test
  # Each text with the names, the owner, and the side (nil for any).
  FOUND = {
    "Shop.stub(:name, 1) { run }" => [[["name"], ["Shop"], true]],
    "Shop.stubs(:name).returns(1)" => [[["name"], ["Shop"], true]],
    "Shop.expects(:name).with(1).once" => [[["name"], ["Shop"], true]],
    "Shop.stubs(name: 1, total: 2)" => [[%w[name total], ["Shop"], true]],
    "Shop.any_instance.stubs(\"name\").returns(1)" => [[["name"], ["Shop"], false]],
    "Shop.stub_any_instance(:name, 1) { run }" => [[["name"], ["Shop"], false]],
    "shop.stubs(:name).returns(1)" => [[["name"], nil, nil]],
    "Shop.stubs(any).returns(1)" => [[nil, ["Shop"], true]],
    "allow(Shop).to receive(:name).and_return(1)" => [[["name"], ["Shop"], true]],
    "expect(Shop).to receive(:name) { 1 }" => [[["name"], ["Shop"], true]],
    "allow_any_instance_of(Shop).to receive(:name)" => [[["name"], ["Shop"], false]],
    "allow(Shop).to receive_messages(name: 1, total: 2)" => [[%w[name total], ["Shop"], true]],
    "allow(Shop).to receive_message_chain(:orders, :first) { 1 }" => [[["orders"], ["Shop"], true], [["first"], nil, nil]],
    "allow(Shop).to receive_message_chain(\"orders.first\")" => [[["orders"], ["Shop"], true], [["first"], nil, nil]],
    "answer = receive(:name).and_return(1)" => [[["name"], nil, nil]],
    "Shop.stubs(:name).raises(Error).then.returns(1)" => [[["name"], ["Shop"], true]],
    "Shop.stub(:name, -> { log; raise Error }) { run }" => [[["name"], ["Shop"], true]]
  }.freeze

  # What gives no value, or is no stub.
  NONE = ["Shop.stubs(:name).raises(Error)", "Shop.expects(:name).never", "Shop.expects(:name).with(1).raises(Error)", "Shop.stub(:name, -> { raise Error }) { run }",
          "expect(Shop).not_to receive(:name)", "allow(Shop).to receive(:name).and_raise(Error)", "expect(Shop).to receive(:name).and_call_original",
          "allow(Shop).to receive(:name) { raise Error }", "expect(Shop).to have_received(:name)", "stub(:name)", "receive", "Shop.receive(:name)"].freeze

  def test_a_stub_is_a_definition_of_the_name
    FOUND.each { |text, rows| assert_equal rows, stubs(text), text }
  end

  def test_a_stub_that_gives_no_value_is_none
    NONE.each { assert_empty stubs(_1), _1 }
  end

  def test_a_receive_of_the_app_is_no_stub
    assert_empty stubs("def receive(name) = @got << name
  receive(:name)")
    assert_equal [[["name"], ["Shop"], true]], stubs("def receive(name) = @got << name
  Shop.stubs(:name).returns(1)")
  end

  # An object that RSpec makes is of no class of the app.
  def test_a_stub_on_a_double_is_no_definition
    text = "it do\n  page = double(\"Page\", body: 1)\n  allow(page).to receive(:[]).and_return(1)\nend\n"
    assert_empty stubs(text)
    found = [[["[]"], nil, nil]]
    assert_equal found, stubs(text.sub("double(\"Page\", body: 1)", "Page.new"))
    assert_equal found, stubs("#{text}it do\n  page = Page.new\nend\n")
    assert_equal found, stubs("#{text}each { |page| page.size }\n")
    assert_equal found, stubs("#{text}def double(*) = Page.new\n")
    assert_equal found, stubs("#{text}binding.local_variable_set(:page, Page.new)\n")
  end

  # A test starts after the boot, so what the boot runs is Ruby's own.
  def test_a_stub_changes_nothing_in_the_boot
    texts = { "config/initializers/shop.rb" => "ActiveSupport.on_load(:active_record) { prepend Priced }", "test/shop_test.rb" => "Shop.stubs(:on_load).returns(1)
  Row.stubs(:new).returns(1)
  rows.stubs(:each).returns(1)" }
    boot = ->(given) { Sigfactory::ClosedWorld.boot(given, {}, Sigfactory::Redefined.definitions(given)) }

    assert_equal boot.(texts.reject { |path, _| path.start_with?("test") }), boot.(texts)
  end

  private

  def stubs(text)
    Sigfactory::Redefined.definitions("test/shop_test.rb" => text).select { _1.label == Sigfactory::Redefined::STUB }.map { [_1.names, _1.owners, _1.singleton] }
  end
end
