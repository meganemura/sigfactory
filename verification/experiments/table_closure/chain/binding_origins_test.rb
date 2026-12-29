# frozen_string_literal: true

require "minitest/autorun"
require_relative "binding_origins"

class BindingOriginsTest < Minitest::Test
  def test_packaging_is_distinct_from_optional_defaults
    params = Prism.parse("def sell(x, y = nil, *args, flag: false, price: quote, **opts, &block); end").value.statements.body.first.parameters
    assert_equal %i[required nil_default rest literal_default expression_default keyword_rest block],
                 params.compact_child_nodes.map { |param| Chain::BindingOrigins.kind(param) }
  end
end
