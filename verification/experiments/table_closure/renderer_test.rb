# frozen_string_literal: true

require "minitest/autorun"
require_relative "renderer"

class RendererTest < Minitest::Test
  SOURCE = 'render turbo_stream: turbo_stream.replace("shop", partial: "shop/cart", locals: {}), status: :ok'

  def match?(source)
    parsed = Prism.parse(source)
    assert parsed.success?
    Renderer.named_partial?(parsed.value.statements.body.first)
  end

  def test_route
    assert match?(SOURCE)
    [
      ["render ", "other.render "], ["replace", "append"], [".replace", "&.replace"],
      ['"shop/cart"', 'name'], ["status: :ok", "**options"], ["status: :ok", "template: :other"],
      ['"shop"', "record"], ["locals: {}", "**options"], ["locals: {}", "layout: :other"]
    ].each { |before, after| refute match?(SOURCE.sub(before, after)), after }
  end

  def test_syntax_does_not_guarantee_a_truthy_response
    shop = Object.new
    def shop.replace(*) = nil
    assert_equal :fallback, (shop.replace("shop", partial: "shop/cart") || :fallback)
  end
end
