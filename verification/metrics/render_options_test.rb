# frozen_string_literal: true

require "minitest/autorun"
require_relative "render_options"

class RenderOptionsTest < Minitest::Test
  def test_shapes
    counts = YieldScope.count(<<~RUBY, classifier: RenderOptions)
      def a; respond_to { |f| f.html { render :new }; f.json { render json: @a, status: 200 } }; end
      def b; respond_to { |f| f.json { render({json: "ok"}) } }; end
      def c; respond_to { |f| f.json { render json: data, **opts } }; end
      def d; respond_to { |f| f.html { other.render } }; end
      def e; respond_to { |f| f.json { render json: {x: data} } }; end
      def f; respond_to { |f| f.json { render json: {**opts} } }; end
    RUBY
    assert_equal({"json_ivar+status/positional": 1, json_str: 1, dynamic: 1,
                  json_hash_static_keys: 1, json_hash_splat: 1}, counts)
  end
end
