# frozen_string_literal: true

require "minitest/autorun"
require_relative "public_routes"

class PublicRoutesTest < Minitest::Test
  def test_counts_syntax_without_inventing_owners
    counts = PublicRoutes.count(["def self.method_missing(*) = nil", "def f = nil",
      "public_send(:f); x.public_send('other'); def g(key) = public_send(key)"])
    assert_equal 3, counts[:sites]
    assert_equal 1, counts[:handler_defs]
    assert_equal 0, counts[:primitive_defs]
    assert_equal({"implicit/literal_defs_1" => 1, "call_node/literal_defs_0" => 1,
      "implicit/local_variable_read_node" => 1}, counts[:shapes])
    assert_raises(RuntimeError) { PublicRoutes.count(["def"]) }
  end
end
