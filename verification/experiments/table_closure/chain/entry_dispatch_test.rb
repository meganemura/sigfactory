# frozen_string_literal: true

require "minitest/autorun"
require_relative "entry_dispatch"

class EntryDispatchTest < Minitest::Test
  def test_same_selector_and_arguments_do_not_identify_owner
    scan = Chain::EntryDispatch.new
    source = "class Shop; def total(price); end; def pay; total(cost); Cart.total(1); item.total(cost); end; end"
    scan.add_file(Prism.parse(source).value,"shop.rb")
    info = ["shop.rb",1,"total"]
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"total"=>info}},
             "Cart"=>{"itself"=>["<Cart>"],"own"=>{"total"=>["cart.rb",1,"total"]}}}
    id = scan.parameter_id(["::Shop",false,"total"],:price)
    rows = scan.enum_for(:survey,table,Set[id]).to_h
    assert_equal [[:match,false],[:different,true],[:receiver,false]].sort,rows.fetch(id).sort
    info[1] = 2
    assert_includes scan.enum_for(:survey,table,Set[id]).to_h.fetch(id),[:location,false]
  end
end
