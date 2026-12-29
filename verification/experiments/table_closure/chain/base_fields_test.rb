# frozen_string_literal: true

require "minitest/autorun"
require_relative "base_fields"

class BaseFieldsTest < Minitest::Test
  def test_write_rhs_is_read_before_store
    {"@x = @x"=>:early,"@x = 1; @x"=>:after,"@x = 1 if ready; @x"=>:early,
     "@x = 1"=>:none}.each do |body,state|
      node = Prism.parse("def value; #{body}; end").value.statements.body.first
      assert_equal state,Chain::BaseFields.read_order(node,:@x)
    end
  end
end
