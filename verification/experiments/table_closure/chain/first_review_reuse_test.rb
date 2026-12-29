# frozen_string_literal: true

require "minitest/autorun"
require_relative "first_review_reuse"

class FirstReviewReuseTest < Minitest::Test
  Scan = Struct.new(:values,:site) do
    def flow(_) = values
    def call_sites(_) = [site]
  end

  def test_slot_overlap_never_proves_a_definition
    scan = Scan.new(Set["Shop"],Prism.parse("x.price").value.statements.body.first)
    table = {"Shop"=>{"objects"=>["Shop"],"methods"=>{"price"=>["shop.rb",1,"price"]}}}
    check = ->(slot) { Chain::FirstReviewReuse.signature(scan,table,[slot,["price"]]) }
    assert_equal :indexed,check.call(nil).first
    scan.values << :unknown
    assert_equal [:unknown],check.call(nil)
    assert_equal :slot,check.call("a").first
    refute_equal check.call("a"),check.call("b")
    before = check.call("a")
    scan.site = Prism.parse("x.price(1)").value.statements.body.first
    refute_equal before,check.call("a")
    scan.values.delete(:unknown)
    table["Shop"]["methods"]["price"][2] = "cost"
    assert_equal [:opaque],check.call(nil)
  end
end
