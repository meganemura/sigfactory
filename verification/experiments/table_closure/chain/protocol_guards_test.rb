# frozen_string_literal: true

require "minitest/autorun"
require_relative "protocol_guards"

class ProtocolGuardsTest < Minitest::Test
  def test_distinguish_common_mixin_and_class
    modules = %w[Shop Market].to_h { |name| [name,{"objects"=>[name,"Prices","Object","Kernel"]}] }
    modules["Prices"] = {"class"=>false}
    assert_equal :mixin,Chain::ProtocolGuards.common(modules,%w[Shop Market])
    modules["Prices"]["class"] = true
    assert_equal :base,Chain::ProtocolGuards.common(modules,%w[Shop Market])
    assert_equal :empty,Chain::ProtocolGuards.common(modules,[])
  end
end
