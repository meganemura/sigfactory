# frozen_string_literal: true

require "test_helper"
require "sigfactory/partial_locals"

# The locals of a partial with no strict locals, typed from what every render
# of the app passes, on a made-up order card: a render in a form that shows
# its locals gives their types, and one that does not leaves them untyped.
class PartialLocalsTest < Minitest::Test
  CARD = "app/views/orders/_order.html.erb"
  SHOW = "app/views/orders/show.html.erb"
  LEFT = "so sigfactory leaves it untyped"

  def template(path, code, undeclared: nil, locals: nil)
    Sigfactory::Facts::Template.new(default_render: [], path:, handler: "erb", format: "html", owner: nil, owners: [], rendered_by: nil, locals:, undeclared_locals: undeclared,
                                    streamed: nil, unrendered: nil, code:, unread: nil)
  end

  def call(line, keywords = {}, arguments: [], path: SHOW, name: "render", spread: nil)
    Sigfactory::Parameters::Call.new(path:, line:, name:, kind: "typed", receiver: nil, receiver_type: nil, reached: [], arguments:, keywords:, spread:)
  end

  # The types of the card's locals, or the reason of each that has none.
  def decide(page, calls, card: "order.total", undeclared: ["order"], away: {})
    templates = [template(CARD, card, undeclared:), template(SHOW, page)]
    texts = templates.to_h { [_1.path, _1.code] }
    places = Sigfactory::PartialPlaces.new(texts) { true }
    rows = Sigfactory::PartialLocals.new(texts, Set["Order", "Customer"], away:).rows(templates, calls) { |one| places.named(Sigfactory::PartialPlaces.name(one.path)) + places.open }
    rows.to_h { [_1.parameter, _1.type || _1.reason.delete_suffix(", #{LEFT}")] }
  end

  def test_what_every_render_passes_by_name_types_the_local
    page = "render \"orders/order\", order: @order\nrender(\"orders/order\", order: @other)"

    assert_equal({ "order" => "::Order | ::Order & ::Order::_Unsaved" }, decide(page, [call(1, { "order" => "::Order" }), call(2, { "order" => "(::Order & ::Order::_Unsaved)" })]))
  end

  def test_two_classes_give_their_union
    page = "render \"orders/order\", owner: @order\nrender(\"orders/order\", owner: @other)"

    assert_equal({ "owner" => "::Customer | ::Order" }, decide(page, [call(1, { "owner" => "::Order" }), call(2, { "owner" => "::Customer" })], undeclared: ["owner"]))
  end

  def test_a_render_that_leaves_the_name_out_gives_no_local
    page = "render \"orders/order\", owner: @order\nrender(\"orders/order\")"

    assert_equal({ "owner" => "::Order" }, decide(page, [call(1, { "owner" => "::Order" }), call(2)], undeclared: ["owner"]))
  end

  def test_the_records_of_a_collection_are_the_local_it_names
    relation = "::Order::ActiveRecord_Associations_CollectionProxy"
    page = "render partial: \"orders/order\", collection: @orders, as: :row"

    assert_equal({ "row" => "::Order" }, decide(page, [call(1, { "collection" => relation })], undeclared: ["row"]))
    assert_equal({ "order" => "::Order" }, decide("render @orders", [call(1, arguments: [["@orders", relation]])]))
  end

  def test_a_collection_of_any_objects_is_untyped
    page = "render partial: \"orders/order\", collection: @orders"

    assert_match(/gives no type/, decide(page, [call(1, { "collection" => "::Array[::Order]" })]).fetch("order"))
    assert_match(/gives no type/, decide("render @orders", [call(1, arguments: [["@orders", "::String"]])]).fetch("order"))
  end

  def test_a_value_with_nil_or_no_type_is_untyped
    page = "render \"orders/order\", order: @order"

    assert_equal "#{SHOW}:1 passes a value of a type with nil for it", decide(page, [call(1, { "order" => "::Order | nil" })]).fetch("order")
    assert_equal "#{SHOW}:1 passes a value of the type untyped for it", decide(page, [call(1, { "order" => "untyped" })]).fetch("order")
    assert_match(/gives no type/, decide(page, []).fetch("order"))
  end

  def test_a_render_that_hides_its_locals_leaves_them_untyped
    good = "render \"orders/order\", order: @order\n"
    found = [call(1, { "order" => "::Order" })]

    assert_equal({ "order" => "::Order" }, decide(good, found))
    ["render \"orders/order\", **all", "render partial: \"orders/order\", locals: all", "render @anything", "render(name, order: 1)", "stream.replace \"card\", partial: \"orders/order\", locals: { order: 1 }",
     "card = \"orders/order\"", "json.partial! \"orders/order\", locals: { order: 1 }", "render partial: \"orders/order\", collection: rows, as: name"].each do |other|
      refute_equal "::Order", decide(good + other, [*found, call(2, { "locals" => "untyped", "collection" => "::Order::ActiveRecord_Relation" }, arguments: [["name", "untyped"]])]).fetch("order"), other
    end
  end

  def test_two_renders_on_one_line_each_count
    page = "render(\"orders/order\", owner: @order); render(\"orders/other\", owner: @customer)"

    assert_equal({ "owner" => "::Customer | ::Order" }, decide(page, [call(1, { "owner" => "::Order" }), call(1, { "owner" => "::Customer" })], undeclared: ["owner"]))
    assert_match(/gives no type/, decide(page, [call(1, { "owner" => "::Customer" })], undeclared: ["owner"]).fetch("owner"))
  end

  def test_a_local_that_the_partial_writes_has_no_row
    page = "render \"orders/order\", order: @order"

    assert_empty decide(page, [call(1, { "order" => "::Order" })], card: "order = order.first")
    assert_empty decide(page, [call(1, { "order" => "::Order" })], card: "binding")
  end

  def test_a_render_that_the_checker_does_not_read_leaves_it_untyped
    page = "render \"orders/order\", order: @order"
    found = [call(1, { "order" => "::Order" })]

    ["Page.render(partial: \"orders/order\", locals: {})", "ApplicationController.render(name)"].each do |script|
      assert_match(/lib\/mail\.rb may render/, decide(page, found, away: { "lib/mail.rb" => script }).fetch("order"))
    end
  end

  def test_a_library_may_render_the_partial_of_a_record
    page = "render \"orders/order\", order: @customer"

    assert_equal({ "order" => "::Customer | ::Order" }, decide(page, [call(1, { "order" => "::Customer" })]))
  end

  def test_a_record_rendered_alone_gives_the_partial_of_its_class
    page = "render \"orders/order\", order: @order\nrender @customers"
    found = [call(1, { "order" => "::Order" }), call(2, arguments: [["@customers", "::Customer::ActiveRecord_Relation"]])]

    assert_equal({ "order" => "::Order" }, decide(page, found))
    ["def to_partial_path = PATH", "def self.model_name = Order.model_name"].each do |path|
      assert_equal({ "order" => "::Customer | ::Order" }, decide(page, found, away: { "lib/paths.rb" => path }), path)
    end
  end

  def test_a_hash_of_options_that_names_a_partial_by_a_value_leaves_it_untyped
    card = "orders/order"
    given = { "owner" => "::Order" }
    ["options = { partial: path, locals: { owner: 1 } }", "options[:partial] = path", "options.store(\"partial\", path)"].each do |line|
      page = "render \"#{card}\", owner: @order\n#{line}; render(options)"

      assert_equal({ "owner" => "a hash of options in the app's code names a partial by a value" }, decide(page, [call(1, given), call(2)], undeclared: ["owner"]), line)
    end
    page = "render \"#{card}\", owner: @order\nrender(partial: \"rows/row\"); render(@rows)"

    assert_equal({ "owner" => "::Order" }, decide(page, [call(1, given), call(2), call(2)], undeclared: ["owner"]))
  end

  def test_a_template_that_no_view_is_known_to_run_counts_for_what_it_renders
    given = [call(1, { "order" => "::Order" })]
    lone = template("app/views/orders/_lone.html.erb", nil)
    decided = lambda do |away|
      templates = [template(CARD, "order.total", undeclared: ["order"]), template(SHOW, "render \"orders/order\", order: @order"), lone]
      texts = templates.select(&:code).to_h { [_1.path, _1.code] }
      places = Sigfactory::PartialPlaces.new(texts) { true }
      Sigfactory::PartialLocals.new(texts, Set["Order"], away:).rows(templates, given) { |one| places.named(Sigfactory::PartialPlaces.name(one.path)) + places.open }.map(&:type)
    end

    assert_empty decided.call({})
    assert_equal ["::Order"], decided.call({ lone.path => "def template\nlink_to(title)\nend" })
    assert_equal [nil], decided.call({ lone.path => "def template\nrender(\"orders/order\", order: 1)\nend" })
  end

  def test_the_note_keeps_every_line
    read = Sigfactory::Templates::Read.new(path: CARD, checked: "#{CARD}.rb", text: "class X; def template; order = 1; order.total\nend; end\n", lines: 1, view: "::X", start: 33, named: {})

    assert_equal "class X; def template; order = 1; order.total\n# @type var order: ::Order\nend; end\n", Sigfactory::Templates.with_passed(read, { "order" => "::Order" }).text
  end
end
