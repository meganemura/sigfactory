# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_entries"

class JointEntriesTest < Minitest::Test
  def survey(calls)
    scan = Chain::JointEntries.new
    tree = Prism.parse("class Shop; def total(price: 0,tax: 0); end; def cart; #{calls}; end; end")
    assert tree.success?
    scan.add_file(tree.value,"shop.rb")
    key = ["::Shop",false,"total"]
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"total"=>["shop.rb",1,"total"]}}}
    rows = {scan.method_id(key)=>%i[price tax].map { |n| scan.parameter_id(key,n) }}
    scan.enum_for(:survey_joint,table,rows).to_h
  end

  def test_separate_calls_do_not_form_a_pair
    refute survey("total(price: 1); total(tax: 2)").key?(:joint)
    assert_equal 2,survey("total(price: 1, tax: 2)").fetch(:matched_pair).size
    refute survey("total(price: item.price, tax: 2)").key?(:matched_pair)
    refute survey("item.total(price: 1, tax: 2)").key?(:match)
  end
end
