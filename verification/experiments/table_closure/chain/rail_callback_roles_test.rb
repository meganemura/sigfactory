# frozen_string_literal: true

require "minitest/autorun"
require_relative "rail_callback_roles"

class RailCallbackRolesTest < Minitest::Test
  def role(text)
    Chain::RailCallbackRoles.role(Prism.parse(text).value.statements.body.first)
  end

  def test_registration_and_callback_return_differ
    assert_equal :bare,role("respond_to { |f| f.html }")
    assert_equal :selected,role("respond_to { |f| f.html; f.json { render } }")
    assert_equal :control,role("transaction { break false }")
    assert_equal :yielded,role("transaction { value }")
    assert_equal :unknown,role("transaction(&callback)")
    assert_equal :record,role("create { |item| item.save }")
  end
end
