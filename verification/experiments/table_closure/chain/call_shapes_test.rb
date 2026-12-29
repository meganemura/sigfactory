# frozen_string_literal: true

require "minitest/autorun"
require_relative "call_shapes"

class CallShapesTest < Minitest::Test
  def advance(code,entry = 0)
    call = Prism.parse(code).value.statements.body.first
    modules = { "Array" => { "objects" => ["Array"], "methods" => { "join" => entry } } }
    Chain::CallShapes.advance(Set["Array"],"join",call,modules)
  end

  def test_native_sensitivity_excludes_bad_bindings_and_replacement
    assert_equal Set["String"], advance("[].join")
    assert_equal Set["String"], advance("[].join(separator)")
    assert_equal Set[:unknown], advance("[].join(*args)")
    assert_equal Set[:unknown], advance("[].join(a,b)")
    assert_equal Set[:unknown], advance("[].join",["shop.rb",1,"join"])
    assert_equal Set[:unknown], advance("[].join { nil }")
  end
end
