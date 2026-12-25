# frozen_string_literal: true

require "test_helper"

# Which places of the code may render a partial of a name.
class PartialPlacesTest < Minitest::Test
  def places(name, text, path: "app/helpers/rows_helper.rb", &on_view)
    found = Sigfactory::PartialPlaces.new({ path => text }, &on_view || ->(_) { true })
    [*found.named(name), *found.open].map { [_1.owner, _1.def_node&.name, _1.module] }.uniq
  end

  def helper(body) = "module Shop\n  module RowsHelper\n    def rows(given) = #{body}\n  end\nend\n"

  IN_ROWS = [["::Shop::RowsHelper", :rows, true]].freeze

  NAMED = [
    'render("row")', 'render(:row)', 'render("parcels/row")', 'render("parcels/_row.html.erb")', 'render(partial: "row", locals: given)',
    'render({ partial: "parcels/row" })', 'render(partial: "page", layout: "row")', 'json.partial!("parcels/row", given: 1)',
    'given.broadcast_append(partial: "row")', 'later("parcels/row")', 'render("page", layout: "parcels/row")'
  ].freeze

  # Each may render any partial.
  OPEN = [
    "render(given)", "render(*given)", "render(**given)", "render(partial: given)", 'render("#{given}/page")',
    "render(collection: given)", "given.broadcast_append(partial: given)", "public_send(:render, given)", 'send("render", given)', "given.map(&:render)",
    'render(given ? "page" : "row")', 'render("page", given)', "render(layout: given) { 1 }", "view_context.render(given)"
  ].freeze

  # Each of them asks another object, and counts once a view is given on.
  ASKED = ["given.render(rows)", "given.sheet.render(rows, 1)"].freeze

  # None of these can render the partial.
  OTHERS = [
    'render("page")', 'render(partial: "page", locals: { given: })', 'render(partial: "page", collection: given)', "render(json: given)", "given.label(:row)", '"row"',
    "given.parse(render: { row: 1 })", 'render("page", layout: given)', 'render(action: "page", layout: !given)', 'render("page", locals: { given: })', "render"
  ].freeze

  def test_a_render_that_names_the_partial_is_a_place
    NAMED.each { |body| assert_equal IN_ROWS, places("row", helper(body)), body }
  end

  def test_a_render_that_does_not_say_what_it_renders_is_a_place_of_every_partial
    OPEN.each { |body| assert_equal IN_ROWS, places("row", helper(body)), body }
  end

  def test_who_has_the_view_with_no_self_in_the_text
    kept = "class KeptRow\n  def show(name) = @page.render(name)\nend\n"
    own = [["::KeptRow", :show, false]]
    assert_empty places("row", kept)
    ["tap { |page| KeptRow.new(page) }", "self.then { KeptRow.new(it) }", "yield_self(&KeptRow)"].each { |body| assert_equal own, places("row", kept + helper(body)), body }
    ["given.tap { |page| KeptRow.new(page) }", "given.then { 1 }"].each { |body| assert_empty places("row", kept + helper(body)), body }
    # Rails gives a form builder a view, and what another class asks to render has none.
    builder = "class RowBuilder < ActionView::Helpers::FormBuilder\n  def row(name) = @template.render(name)\nend\n"
    assert_equal [["::RowBuilder", :row, false]], places("row", builder)
    assert_equal [["::RowBuilder", :row, false]], places("row", builder + kept)
  end

  def test_a_render_that_another_object_is_asked_counts_where_a_view_is_given_on
    ASKED.each do |body|
      assert_empty places("row", helper(body)), body
      assert_equal IN_ROWS, places("row", helper("(Sheet.new(self) && #{body})")), body
      assert_equal IN_ROWS, places("row", helper("(Sheet.new(view_context) && #{body})")), body
      assert_equal IN_ROWS, places("row", helper("(Sheet.to_json(resolver: helpers) && #{body})")), body
      assert_empty places("row", helper("(Rails.application.importmap.to_json(resolver: self) && #{body})")), body
      # The word `helpers` in the def may be what the object it asks holds.
      assert_equal IN_ROWS, places("row", helper("(Rails.application.importmap.to_json(resolver: helpers) && #{body})")), body
      assert_equal IN_ROWS, places("row", helper("(Rails.application.importmap.to_json(resolver: 1, other: helpers) && #{body})")), body
      assert_empty places("row", "json||=JbuilderTemplate.new(self); #{body}", path: "app/views/rows/show.json.jbuilder"), body
      assert_equal [[nil, nil, false]], places("row", "json||=Sheet.new(self); #{body}", path: "app/views/rows/show.json.jbuilder"), body
      assert_empty places("row", "#{helper(body)}module Sheet\n  extend self\nend\n"), body
      assert_equal IN_ROWS, places("row", "#{helper(body)}class Sheet\n  def render_in(view) = @view = view\nend\n"), body
      assert_equal IN_ROWS, places("row", "#{helper(body)}module Pages\n  included { define_method(:sheet) { Sheet.new(self) } }\nend\n"), body
      assert_equal IN_ROWS, places("row", "#{helper(body)}class ParcelsController\n  def show = Sheet.new(self)\nend\n"), body
      assert_empty places("row", "#{helper(body)}class Parcel\n  def show = Sheet.new(self)\nend\n") { _1 != "::Parcel" }, body
    end
  end

  def test_an_open_render_says_the_one_value_that_names_the_partial
    given = ->(body) { Sigfactory::PartialPlaces.new({ "a.rb" => helper(body) }) { true }.open.map { _1.given&.slice } }

    assert_equal ["@above"], given.("render(@above)")
    assert_equal ["@above"], given.("render(partial: @above, locals: { given: })")
    assert_equal ["given.rows"], given.("render(collection: given.rows)")
    assert_equal ["*given"], given.("render(*given)")
    assert_equal [nil], given.("render(**given)")
  end

  def test_other_code_is_none
    OTHERS.each { |body| assert_empty places("row", helper(body)), body }
    assert_empty places("row", "get \"/parcels/:id/row\", to: \"parcels#row\"\nget \"parcels/row\"\n", path: "config/routes.rb")
  end

  def test_a_place_says_the_class_around_it
    text = "class ParcelsController\n  before_action { render partial: \"row\" }\n\n  def self.page = render(\"row\")\nend\nrender \"row\"\n"

    assert_equal [["::ParcelsController", nil, false], ["::ParcelsController", :page, false], [nil, nil, false]], places("row", text)
  end
end
