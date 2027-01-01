# frozen_string_literal: true

# The handler gives Reflect a method body. A yield anywhere in it
# must leave every render, local and constant at its own position.
# Render lookup follows the view's prefixes in order.
require "test_helper"
require "hegel"
require "sigfactory/reflect"

class TemplateTreeTest < Minitest::Test
  include Hegel::Syntax::Methods

  def contains?(node, token)
    node == token || (node.is_a?(Array) && node.any? { contains?(_1, token) })
  end

  def test_a_view_block_uses_the_literal_layout_as_its_partial
    reader = Sigfactory::Reflect
    [
      'render layout: "shared/card", locals: { title: "x" } do; render "body"; end',
      'render(locals: {}, layout: "shared/card") { render "body" }'
    ].each do |code|
      tree = reader.template_tree(code)
      assert_equal ["shared/card"], reader.view_layouts([{ path: "page", code: }]).fetch("page")
      assert_equal ["body"], reader.partial_names(tree, bare: true)
      assert_empty reader.partial_names(tree, bare: false)
    end
    [
      'render layout: "shared/card"', 'render(layout: "shared/card", **options) {}',
      'render(layout: "shared/#{card}") {}', 'other.render(layout: "shared/card") {}',
      'render(layout: "shared/card", layout: name) {}', 'render(layout: "card") {}',
      'render(layout: "shared/card", partial: "other") {}', 'render {}'
    ].each do |code|
      assert_empty reader.view_layouts([{ path: "page", code: }]).fetch("page", [])
    end
  end

  def test_another_view_can_render_the_same_layout
    render = 'render layout: "shared/card" do; end'
    page = { path: "page", code: "@output_buffer.append= #{render}" }
    assert_equal ["shared/card"], Sigfactory::Reflect.view_layouts([page]).fetch("page")
    [
      '@other.instance_eval { render(@opts) { body } }',
      '@other.render(@opts) { body }',
      'render(@opts, &content)', 'render @opts, &content',
      'render(**opts) do; body; end'
    ].each do |code|
      assert_empty Sigfactory::Reflect.view_layouts([page, { path: "unknown", code: }])
    end
    Dir.mktmpdir do |root|
      assert_equal ["shared/card"], Sigfactory::Reflect.view_layouts([page], root).fetch("page")
      File.write(File.join(root, "helper.rb"), "def frame; render(@opts) { body }; end")
      assert_empty Sigfactory::Reflect.view_layouts([page], root)
    end
    quoted = { path: "other", code: '@other.instance_eval { render("layout": "shared/card") {} }' }
    assert_empty Sigfactory::Reflect.view_layouts([page, quoted])
    ["@other.instance_eval", "@other.instance_exec", "delegate", "->"].each do |outer|
      nested = { path: "other", code: "#{outer} do; #{render}; end" }
      assert_empty Sigfactory::Reflect.view_layouts([page, nested])
    end
  end

  def test_the_first_prefix_with_a_partial_wins
    Hegel.test(test_cases: 40, seed: 9) do |tc|
      folders = %w[orders store application]
      paths = folders.reverse.filter_map { |folder| "#{folder}/_label" if tc.draw(booleans) }.to_set
      reader = Sigfactory::Reflect
      assert_equal paths.to_a.last(1), reader.partial_paths("label", folders, paths)
      assert_empty reader.partial_paths("shared/label", folders, paths)
    end
  end

  def test_a_yield_keeps_the_names_and_their_positions
    reader = Sigfactory::Reflect
    Hegel.test(test_cases: 60, seed: 7) do |tc|
      lines = Array.new(tc.draw(integers(min_value: 1, max_value: 6))) { "yield if block_given?" }
      line = tc.draw(integers(min_value: 0, max_value: lines.size))
      column = tc.draw(integers(min_value: 0, max_value: 12))
      lines.insert(line, " " * column + 'render "orders/total", order: order, currency: Shop::Currency')
      tree = reader.template_tree(lines.join("\n"))
      assert_equal ["orders/total"], reader.partial_names(tree, bare: true)
      assert_equal ["order"], reader.bare_names(tree)
      assert_equal ["Shop::Currency"], reader.constant_paths(tree)
      assert contains?(tree, [:@ident, "render", [line + 1, column]])
    end
  end
end
