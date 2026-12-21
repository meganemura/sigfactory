# frozen_string_literal: true

require_relative "test_helper"

class ViewTagsTest < Minitest::Test
  Facts = Sigfactory::Facts
  Helper = "ActionView::Helpers::TagHelper"

  def test_tag_builder_contract_needs_the_view_and_the_synthetic_element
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
    replaced = facts.with(views: [view.with(helper_methods: [tag])])
    refute_includes render.call(replaced).fetch("money_helper.rbs"), "H_view_tags"
    refute_includes render.call(facts, {}).fetch("money_helper.rbs"), "H_view_tags"
    ENV.delete("SIGFACTORY_VIEW_TAGS")
    refute_includes render.call(facts).fetch("money_helper.rbs"), "H_view_tags"
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_VIEW_TAGS"
  ensure
    ENV["SIGFACTORY_VIEW_TAGS"] = before
  end
end
