# frozen_string_literal: true

require "test_helper"

# Which places of the code may render a partial of a name.
class PartialPlacesTest < Minitest::Test
  def places(name, text, path: "app/helpers/rows_helper.rb")
    Sigfactory::PartialPlaces.new({ path => text }).of(name).map { [_1.owner, _1.def_node&.name, _1.module] }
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
    "render(given)", "render(*given)", "render(**given)", "render(partial: given)", 'render("page", layout: given)', 'render("#{given}/page")',
    "render(collection: given)", "given.broadcast_append(partial: given)", "public_send(:render, given)", 'send("render", given)', "given.map(&:render)",
    'render(given ? "page" : "row")', 'render("page", given)'
  ].freeze

  # None of these can render the partial.
  OTHERS = [
    'render("page")', 'render(partial: "page", locals: { given: })', 'render(partial: "page", collection: given)', "render(json: given)", "given.label(:row)", '"row"',
    "given.parse(render: { row: 1 })", 'render("page", locals: { given: })', "render"
  ].freeze

  def test_a_render_that_names_the_partial_is_a_place
    NAMED.each { |body| assert_equal IN_ROWS, places("row", helper(body)), body }
  end

  def test_a_render_that_does_not_say_what_it_renders_is_a_place_of_every_partial
    OPEN.each { |body| assert_equal IN_ROWS, places("row", helper(body)), body }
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
