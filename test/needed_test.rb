# frozen_string_literal: true

require "test_helper"

# What a check says where a call is refused against an interface: what the
# method needs of the value, in the method's words.
class NeededTest < Minitest::Test
  Interfaces = Sigfactory::Interfaces

  TEXT = <<~RUBY
    Card.new(order)
    greeting.heading(order)
    greeting.heading(card.titled(order), 1)
    greeting.shown(person: order)
    greeting.heading order.name
  RUBY

  def decision(owner, method, asks, given: [])
    Interfaces::Decision.new(owner:, method:, parameter: "person", asks:, passes: [], body: "interface", given:, block: false, path: "q.rb", line: 1, reason: nil, kept: false)
  end

  def given(truth, asks) = Interfaces::Given.new(flag: "full", truth:, omitted: truth == "false", asks:, passes: [])

  def said(message, line, column, decisions)
    row = Sigfactory::Diagnostic.new(path: "app/a.rb", line:, column:, severity: "error", id: "Ruby::ArgumentTypeMismatch", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::Needed.new(decisions).rewrite(row) { TEXT }
  end

  def refused(interface) = "Cannot pass a value of type `(::Order & ::Order::_Unsaved)` as an argument of type `#{interface}`"

  def test_a_refused_value_is_said_with_what_the_method_needs
    heading = decision("::Greeting", "heading", ["name"])
    titled = decision("::Card", "self.titled", %w[name size title])
    all = [heading, titled, decision("::Card", "initialize", ["name"]), decision("::Greeting", "shown", ["name"])]

    assert_equal "Cannot pass `Order` as `person`: `Greeting#heading` needs a value that answers `name`", said(refused("::Sigfactory::_Needs_name"), 2, 17, all).message
    assert_equal "Cannot pass `Order` as `person`: `Card.titled` needs a value that answers `name`, `size`, and `title`", said(refused("(::Sigfactory::_Needs_name_and_size_and_title & ::Object)?"), 3, 29, all).message
    assert_equal "Cannot pass `Order` as `person`: `Card#initialize` needs a value that answers `name`", said(refused("::Sigfactory::_Needs_name"), 1, 9, all).message
    assert_equal "Cannot pass `Order` as `person`: `Greeting#shown` needs a value that answers `name`", said(refused("::Sigfactory::_Needs_name"), 4, 23, all).message
    assert_equal ["needs", "person"], [said(refused("::Sigfactory::_Needs_name"), 2, 17, all).kind, said(refused("::Sigfactory::_Needs_name"), 2, 17, all).name]
  end

  def test_a_call_that_no_overload_takes_is_said_with_the_flag
    message = "Cannot find compatible overloading of method `shown` of type `::Greeting`"
    needs = ->(*cases) { said(message, 4, 0, [decision("::Greeting", "shown", %w[name size], given: cases)]).message }

    assert_equal "`Greeting#shown` takes no such call: `person` has to be a value that answers `name`, and `size` too when `full` is true", needs.(given("false", ["name"]), given("true", %w[name size]))
    assert_equal "`Greeting#shown` takes no such call: `person` has to be a value that answers `size` when `full` is true", needs.(given("false", []), given("true", ["size"]))
    assert_equal "`Greeting#shown` takes no such call: `person` has to be a value that answers `name` when `full` is false or nil, and `size` when `full` is true", needs.(given("false", ["name"]), given("true", ["size"]))
  end

  def test_the_class_that_a_library_takes_is_said_by_its_name
    heading = decision("::Greeting", "heading", ["::Customer"])
    both = decision("::Greeting", "heading", %w[::Customer shoe_size])
    assert_equal "Cannot pass `Order` as `person`: `Greeting#heading` needs a value of class `Customer`", said(refused("(::Customer | false | nil)"), 2, 17, [heading]).message
    assert_equal "Cannot pass `Order` as `person`: `Greeting#heading` needs a value of class `Customer` that answers `shoe_size`", said(refused("(::Customer & ::Sigfactory::_Needs_shoe_size)"), 2, 17, [both]).message
    # A class whose name starts with the same letters is another one.
    assert_equal refused("::Customer::Row"), said(refused("::Customer::Row"), 2, 17, [heading]).message
    assert_equal refused("::CustomerRow"), said(refused("::CustomerRow"), 2, 17, [heading]).message

    message = "Cannot find compatible overloading of method `shown` of type `::Greeting`"
    needs = ->(*cases) { said(message, 4, 0, [decision("::Greeting", "shown", ["::Customer"], given: cases)]).message.partition("has to be ").last }
    assert_equal "a value that answers `name`, and is of class `Customer` when `full` is true", needs.(given("false", ["name"]), given("true", %w[::Customer name]))
    assert_equal "a value that answers `name` when `full` is false or nil, and is of class `Customer` and answers `size` when `full` is true", needs.(given("false", ["name"]), given("true", %w[::Customer size]))
    assert_equal "a value of class `Customer` that answers `size` when `full` is true", needs.(given("false", ["::Customer"]), given("true", %w[::Customer size]))
  end

  def test_the_type_of_a_place_is_said_as_a_type
    text = ->(type, *asks) { said(refused(type), 2, 17, [decision("::Greeting", "heading", asks)]).message }
    assert_equal "Cannot pass `Order` as `person`: `Greeting#heading` needs a value of type `Integer | String`", text.("(::Integer | ::String)", "=::Integer | ::String")
    assert_equal "Cannot pass `Order` as `person`: `Greeting#heading` needs a value of type `String` that answers `shoe_size`", text.("(::String & ::Sigfactory::_Needs_shoe_size)", "=::String", "shoe_size")
  end

  def test_the_words_of_the_checker_stay_where_the_method_is_not_known
    heading = decision("::Greeting", "heading", ["name"])
    other = decision("::Card", "heading", ["name"])
    message = refused("::Sigfactory::_Needs_name")

    assert_equal message, said(message, 2, 17, [heading, other]).message
    assert_equal message, said(message, 5, 0, [heading]).message
    assert_equal refused("::String"), said(refused("::String"), 2, 17, [heading]).message
    assert_equal "Type `::Order` does not have method `nme`", said("Type `::Order` does not have method `nme`", 2, 17, [heading]).message
    overload = ->(name, type) { "Cannot find compatible overloading of method `#{name}` of type `#{type}`" }
    assert_equal overload.("heading", "::Greeting"), said(overload.("heading", "::Greeting"), 2, 0, [other]).message
    # Another class has a `new` and a `heading` of its own, and so may one below.
    made = decision("::Card", "initialize", ["name"])
    built = decision("::Card", "self.titled", ["name"])
    { "new" => ["singleton(::Order)", "singleton(::Card::Note)", "::Card"], "heading" => ["::Order", "singleton(::Card)", "(::Card | ::Order)"], "titled" => ["::Card", "singleton(::Order)"] }.each do |name, types|
      types.each { |type| assert_equal overload.(name, type), said(overload.(name, type), 1, 0, [made, other, built]).message, type }
    end
    { "new" => ["singleton(::Card)", "Card#initialize"], "heading" => ["(::Card & ::Card::_Unsaved)", "Card#heading"], "titled" => ["singleton(::Card)", "Card.titled"] }.each do |name, (type, called)|
      assert_equal "`#{called}` takes no such call: `person` has to be a value that answers `name`", said(overload.(name, type), 1, 0, [made, other, built]).message
    end
  end
end
