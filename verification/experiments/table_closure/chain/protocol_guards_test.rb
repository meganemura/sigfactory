# frozen_string_literal: true

require "minitest/autorun"
require_relative "protocol_guards"

class ProtocolGuardsTest < Minitest::Test
  def test_distinguish_common_mixin_and_class
    modules = %w[Shop Market].to_h { |name| [name,{"objects"=>[name,"Prices","Object","Kernel"]}] }
    modules["Prices"] = {"class"=>false}
    assert_equal :mixin,Chain::ProtocolGuards.common(modules,%w[Shop Market])
    assert_equal :incidental,Chain::ProtocolGuards.coverage(modules,%w[Shop Market],%w[price])
    modules["Prices"]["methods"] = {"price"=>["shop.rb",2]}
    assert_equal :one_provider,Chain::ProtocolGuards.coverage(modules,%w[Shop Market],%w[price])
    assert_equal :partial,Chain::ProtocolGuards.coverage(modules,%w[Shop Market],%w[price tax])
    modules["Prices"]["class"] = true
    assert_equal :base,Chain::ProtocolGuards.common(modules,%w[Shop Market])
    assert_equal :empty,Chain::ProtocolGuards.common(modules,[])
  end
end
