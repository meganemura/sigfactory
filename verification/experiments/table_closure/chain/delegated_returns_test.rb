# frozen_string_literal: true

require "minitest/autorun"
require "tempfile"
require_relative "delegated_returns"

class DelegatedReturnsTest < Minitest::Test
  class Shop < Chain::DelegatedArguments
    def initialize(path)
      methods = %w[start middle finish].each_with_index.to_h { |name,i| [name,["/runbox/gems/shop.rb",i+1,name]] }
      super({"constants"=>[],"modules"=>{"Shop"=>{"objects"=>["Shop"],"methods"=>methods}}},Set.new)
      @rbs = Object.new
      @rbs.define_singleton_method(:pinned_source) { |_| [nil,path] }
      @rbs.define_singleton_method(:gem_contract) { |*args,**opts| :no_signature_files }
    end

    def run_call(file,code)
      call = Prism.parse(code).value.statements.body.first
      gem_literal(file,1,"start",call: call,receiver: "::Shop") do |type,inner|
        nested_gem_exit(type,inner,[])
      end
    end
  end

  def check(body,code)
    Tempfile.create(["shop",".rb"]) do |file|
      file.puts("def start(x) = middle(x)","def middle(y) = finish(y)","def finish(z); #{body}; end")
      file.flush
      Shop.new(file.path).run_call(file.path,code)
    end
  end

  def test_delegation
    assert_equal Set["::String"],check("z",'start("value")')
    assert_equal Set["::Shop"],check("self","start(input)")
    assert_equal :other_exit,check("z","start(input)")
  end

  def test_stops
    assert_equal :other_exit,check("start(z)","start(1)")
    assert_equal :other_exit,check("z = input; z","start(1)")
    assert_equal :other_exit,check("return input if flag; z","start(1)")
    assert_equal :shape,check("z","start(1,2)")
  end
end
