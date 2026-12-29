# frozen_string_literal: true

require "minitest/autorun"
require_relative "query_audit"

class QueryAuditTest < Minitest::Test
  def test_state_projection
    compare = ->(tag) { Chain::QueryAudit.compare(Set["Shop"], [:typed, tag]) }
    assert_equal :same, compare.call("::Shop | nil")
    assert_equal :state, compare.call("::Shop | ::Shop & ::Shop::_Unsaved | nil")
    assert_equal :complex, compare.call("::Shop & ::Branch::_Unsaved")
    assert_equal :different, compare.call("::Branch")
    assert_equal :complex, compare.call("::Shop | ::Branch")
  end

  def test_non_model_alternative
    scan = Chain::QueryAudit.new
    scan.scan(Prism.parse("class Shop; def sell; @item.price; end; end").value)
    modules = %w[Item Quote].to_h do |name|
      [name, { "class" => true, "objects" => [name], "methods" => { "price" => [] } }]
    end
    modules["Item"]["objects"] << "ActiveRecord::Base"
    assert_equal({ [:untyped, :many] => 1 }, scan.audit_fields(modules, "v:::Shop@item" => [:untyped]))
  end
end
