# frozen_string_literal: true

require "minitest/autorun"
require_relative "local_scopes"

class LocalScopesTest < Minitest::Test
  def test_unrelated_blocks
    {"each { |v| v.call }"=>false,"each { x = 2 }"=>true,
     "each { |x| x }"=>true,"each { use(x) }"=>true}.each do |code,risky|
      node = Prism.parse("def read; x=1; #{code}; x; end").value.statements.body.first
      result = Chain::LocalScopes.sources(node,node.body.body.last)
      assert_equal risky,result.include?(:scope)
    end
  end
end
