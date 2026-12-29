# frozen_string_literal: true

require "minitest/autorun"
require_relative "rest_dispatch"

class RestDispatchTest < Minitest::Test
  def accepts(formals,actual)
    tree = Prism.parse("def f(#{formals}); end; f(#{actual})")
    assert tree.success?
    method,call = tree.value.statements.body
    Chain::RestDispatch.allocate.accepts?(method.parameters,call)
  end

  def test_rest_is_not_an_extra_required_value
    assert accepts("a,*tail,&block","1,2,3")
    assert accepts("*tail","")
    refute accepts("a,*tail","")
    assert accepts("a,b=nil,**opts","1,2")
    refute accepts("a,b=nil,**opts","1,2,3")
  end

  def test_unsupported_shapes
    refute accepts("*tail","*args")
    refute accepts("*tail","k: 1")
    refute accepts("*tail,k:","1")
    refute accepts("*tail,last","1")
    refute accepts("...","1")
  end
end
