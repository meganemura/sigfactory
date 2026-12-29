# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_roles"

class EntryRolesTest < Minitest::Test
  def messages(body)
    node = Prism.parse("def f(x); #{body}; end").value.statements.body.first
    Chain::EntryRoles.messages(node,node.parameters.requireds.first)
  end

  def test_direct_use_only
    assert_equal [:size],messages("x.size; x.size")
    assert_empty messages("x = []; x.size")
    assert_empty messages("x&.size")
    assert_empty messages("x.send(:size)")
    assert_empty messages("items.each { |x| x.size }")
  end
end
