# frozen_string_literal: true

require "minitest/autorun"
require_relative "forwarded_lookup"

class ForwardedLookupTest < Minitest::Test
  def test_forwarded_value_must_bind_to_checked_formal
    scan = Chain::ExplicitCeiling.new
    reader = Struct.new(:node) { def body(*) = node }.new
    tree = Prism.parse("def total(price); Store.charge(price); end").value.statements.body.first
    call = tree.body.body.first
    read = call.arguments.arguments.first
    table = {"Store"=>{"itself"=>["<Store>"],"own"=>{"charge"=>["/gems/store.rb",1,"charge"]}}}
    resolve = -> { Chain::ForwardedLookup.resolve(scan,reader,table,call,read,["::Store",true,"charge"]) }
    assert_equal [:gem,:unverified],resolve.call
    reader.node = Prism.parse("def charge(*items); end").value.statements.body.first
    assert_equal [:gem,:unbound],resolve.call
    reader.node = Prism.parse("def charge(cost); raise unless Integer === cost; end").value.statements.body.first
    assert_equal [:gem,:bound,:reject],resolve.call
  end
end
