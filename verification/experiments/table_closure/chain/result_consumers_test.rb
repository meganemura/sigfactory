# frozen_string_literal: true

require "minitest/autorun"
require_relative "result_consumers"

class ResultConsumersTest < Minitest::Test
  def test_exact_location_required
    source = "class Shop; def price; lookup; end; def total; price.round; price.zero?; end; end"
    scan = Chain::ResultConsumers.new
    scan.add_file(Prism.parse(source).value,"shop.rb")
    key = scan.method_id(["::Shop",false,"price"])
    info = ["shop.rb",1,"price"]
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"price"=>info}}}
    assert_equal :several,scan.index(table,[key])[key]
    info[0] = "cart.rb"
    assert_equal :name_only,scan.index(table,[key])[key]
    info.replace(["shop.rb",2,"price"])
    assert_equal :name_only,scan.index(table,[key])[key]
  end
end
