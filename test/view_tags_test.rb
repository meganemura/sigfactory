# frozen_string_literal: true

require_relative "test_helper"

class ViewTagsTest < Minitest::Test
  Facts = Sigfactory::Facts
  Helper = "ActionView::Helpers::TagHelper"

  def test_tag_builder_contract_needs_the_view_and_the_synthetic_element
    image_before = ENV.delete("SIGFACTORY_VIEW_IMAGE")
    before = ENV["SIGFACTORY_VIEW_TAGS"]
    tag = Facts::Method.new(name: "tag", singleton: false, visibility: "public", attribute_writer: false,
      parameters: %w[name options open escape].map { Facts::Parameter.new(kind: "opt", name: _1) })
    outside = Shop.facts.outside.map do |row|
      next row unless row.namespace.name == Helper

      row.with(namespace: row.namespace.with(defined_methods: [tag]))
    end
    view = Facts::View.new(owner: "::OrdersController", helpers: ["MoneyHelper", Helper], helper_methods: [])
    facts = Shop.facts.with(outside: outside, views: [view])
    outline = Sigfactory::Workspace.new(Shop::DIR).send(:tag_builder, %w[div object_id])
    render = ->(app, evidence = { "H_view_tags" => "no builder references" }) do
      Sigfactory::Signatures.of(app, Shop.declarations, [outline], [], written: evidence)
    end
    ENV["SIGFACTORY_VIEW_TAGS"] = "1"
    files = render.call(facts)
    helper = files.fetch("money_helper.rbs")
    builder = files.fetch("action_view/helpers/tag_helper/tag_builder.rbs")
    assert_includes helper, "def tag: () -> ::ActionView::Helpers::TagHelper::TagBuilder | "
    assert_match(/def div: .* -> ::String .* -> untyped$/, builder)
    assert_match(/def div: .* -> ::String \| .* \?\{ \(\?\) -> untyped \} -> untyped$/, builder)
    refute_match(/def object_id: .* -> ::String/, builder)
    RBS::Parser.parse_signature(helper)
    RBS::Parser.parse_signature(builder)
    source = outside.find { _1.namespace.name == Helper }
    image = tag.with(name: "image_tag", parameters: [Facts::Parameter.new(kind: "req", name: "source"), tag.parameters.first])
    asset = source.with(namespace: source.namespace.with(name: "ActionView::Helpers::AssetTagHelper", defined_methods: [image]))
    app = facts.with(outside: outside.reject { _1.namespace.name == asset.namespace.name } + [asset])
    signature = ->(input) { render.call(input).fetch("money_helper.rbs") }
    refute_includes signature.call(app), "H_image"
    ENV["SIGFACTORY_VIEW_IMAGE"] = "1"
    assert_match(/H_image.*def image_tag: .* -> ::String$/, signature.call(app))
    RBS::Parser.parse_signature(signature.call(app))
    refute_includes render.call(app).fetch("action_view/helpers/asset_tag_helper.rbs"), "H_image"
    refute_includes signature.call(app.with(views: [view.with(helper_methods: [image])])), "H_image"
    refute_includes signature.call(app.with(views: [view.with(helper_methods: [tag])])), "H_image"
    refute_includes signature.call(app.with(outside: app.outside.map { |row| row == asset ? row.with(app_methods: [image]) : row })), "H_image"
    replaced = facts.with(views: [view.with(helper_methods: [tag])])
    refute_includes render.call(replaced).fetch("money_helper.rbs"), "H_view_tags"
    refute_includes render.call(facts, {}).fetch("money_helper.rbs"), "H_view_tags"
    ENV.delete("SIGFACTORY_VIEW_TAGS")
    refute_includes render.call(facts).fetch("money_helper.rbs"), "H_view_tags"
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_VIEW_TAGS"
  ensure
    ENV["SIGFACTORY_VIEW_IMAGE"] = image_before
    ENV["SIGFACTORY_VIEW_TAGS"] = before
  end
end
