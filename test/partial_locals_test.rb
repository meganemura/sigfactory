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

  # Each of these passes an order by its name on line 1, and something else in
  # a way that no render of the partial shows.
  def test_what_adds_a_local_unseen_leaves_every_local_untyped
    good = "render \"orders/order\", owner: @order\n"
    found = [call(1, { "owner" => "::Order" })]

    assert_equal({ "owner" => "::Order" }, decide(good, found, undeclared: ["owner"]))
    ["with_options(owner: 1) { |v| v.render(\"orders/order\") }", "with_options(owner: 1) { render(\"orders/order\") }", "with_options(owner: 1, &shown)", "send(:with_options, owner: 1)",
     "with_options(owner: 1).render(\"orders/order\")", "options = { partial: \"plain\", spacer_template: path, locals: { owner: 1 } }; render(options)",
     "options = { layout: path, locals: { owner: 1 } }; render(options) { 1 }", "options = { collection: rows, locals: { owner: 1 } }; render(options)", "options = { partial: path, locals: { owner: 1 } }; render(options)",
     "options = { partial: \"order\", locals: { owner: 1 } }; render(options)", "json.partial! partial: \"orders/order\", owner: 1",
     "order.broadcast_append_to \"orders\", locals: { owner: 1 }", "order.broadcast_append_to \"orders\", object: 1, as: :owner", "order.broadcast_append_to \"orders\", **all",
     "all[:locals] = { owner: 1 }", "class_eval \"def render(one, two = {}) = super(one, two.merge(owner: 1))\"", "define_method(:view_renderer) { 1 }", "stream.replace(order, partial: order, locals: { owner: 1 })"].each do |other|
      refute_equal "::Order", decide(good + other, [*found, call(2, { "owner" => "1" })], undeclared: ["owner"]).fetch("owner"), other
    end
  end

  def test_a_render_by_a_value_that_may_pass_any_local_leaves_every_local_untyped
    good = "render \"orders/order\", owner: @order\n"
    ["def show_any(*args) = render(*args)", "def show_any(*) = render(*)", "def show_any(...) = render(...)", "def show_any(one, ...) = render(one, ...)", "render template: path, locals: { owner: 1 }",
     "render action: path, locals: { owner: 1 }", "render template: \"orders/show\", layout: path, locals: { owner: 1 }", "render renderable: one", "render inline: \"<%= render path, owner: 1 %>\"", "render inline: text",
     "render :show, template: path, locals: { owner: 1 }", "render \"orders/show\", layout: path, locals: { owner: 1 }", "render path, locals: { owner: 1 }",
     "render template: path, layout: \"plain\", locals: { owner: 1 }", "render template: path, json: 1, locals: { owner: 1 }"].each do |other|
      refute_equal "::Order", decide(good + other, [call(1, { "owner" => "::Order" })], undeclared: ["owner"]).fetch("owner"), other
    end
  end

  # A controller finds the file of a partial as it finds a page, by the name
  # with the underscore, and gives it the locals.
  def test_the_name_of_the_file_itself_leaves_every_local_of_the_partial_untyped
    good = "render \"orders/order\", owner: @order\n"
    ['render "orders/_order", locals: { owner: 1 }', 'render action: :_order, locals: { owner: 1 }', 'render :_order, locals: { owner: 1 }', 'render template: "orders/_order", locals: { owner: 1 }',
     'render "orders/_order.html", locals: { owner: 1 }', 'render "orders/\\x5forder", locals: { owner: 1 }', 'def _order = render(locals: { owner: 1 })'].each do |other|
      refute_equal "::Order", decide(good + other, [call(1, { "owner" => "::Order" })], undeclared: ["owner"]).fetch("owner"), other
    end
  end

  def test_calls_that_add_nothing_keep_the_types
    good = "render \"orders/order\", owner: @order\n"
    ["render :_other, locals: { owner: 1 }", "render :show, layout: \"plain\", locals: { owner: 1 }", "_order = 1", "render template: \"orders/list\", locals: { owner: 1 }", "render action: :new, status: status", "render json: rows, include: names", "render layout: name", "render file: path, layout: false", "render inline: \"<p></p>\"", "with_options(on: :create) { |v| v.validates(:title) }", "stream.replace \"card\", partial: \"orders/other\", locals: { leaf: 1 }", "render(partial: \"orders/other\", locals: { leaf: 1 })",
     "order.broadcast_append_to \"orders\", target: \"rows\"", "printer.render(text)", "json.partial! \"orders/other\", leaf: 1"].each do |other|
      assert_equal "::Order", decide(good + other, [call(1, { "owner" => "::Order" })], undeclared: ["owner"]).fetch("owner"), other
    end
  end

  def test_a_parameter_of_the_name_in_the_partial_keeps_it_untyped
    page = "render \"orders/order\", owner: @order"
    ["|owner|", "|owner: 1|", "|owner:|", "|*owner|", "|**owner|", "|&owner|", "|(a, owner)|", "|(a, *owner)|", "|a; owner|"].each do |taken|
      assert_empty decide(page, [call(1, { "owner" => "::Order" })], card: "owner.total\neach { #{taken} owner.total }", undeclared: ["owner"]), taken
    end
    assert_empty decide(page, [call(1, { "owner" => "::Order" })], card: "owner.total\ncase a\nin { owner: } then owner\nend", undeclared: ["owner"])
  end

  def test_the_name_of_a_partial_follows_rails_underscore
    locals = Sigfactory::PartialLocals.new({}, Set["PlanBOrder", "Shop::HTMLPage", "Order2Go"])

    assert_equal [["::PlanBOrder"], ["::Shop::HTMLPage"], ["::Order2Go"]], %w[plan_b_order html_page order2_go].map { locals.send(:named_by, _1) }
  end

  def test_a_record_shown_by_another_partial_leaves_the_partials_own_name_untyped
    page = "render \"orders/order\", order: @order"
    found = [call(1, { "order" => "::Order" })]

    assert_equal({ "order" => "::Order" }, decide(page, found, away: { "config/initializers/inflections.rb" => "# inflect.acronym \"HTML\"\n" }))
    ["inflect.acronym \"HTML\"", "class Order\n  include ActionText::Attachable\nend", "class Bill\n  def model_name = Order.model_name\nend"].each do |text|
      assert_nil decide(page, found, away: { "app/models/other.rb" => text }).fetch("order")[/\A::Order/], text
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
      assert_match(/another name than its class's/, decide(page, found, away: { "lib/paths.rb" => path }).fetch("order"), path)
    end
  end

  def test_a_hash_of_options_that_names_a_partial_by_a_value_leaves_it_untyped
    card = "orders/order"
    given = { "owner" => "::Order" }
    ["options = { partial: path }", "options[:partial] = path", "options.store(\"partial\", path)"].each do |line|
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
