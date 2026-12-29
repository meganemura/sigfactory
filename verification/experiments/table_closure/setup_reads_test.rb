# frozen_string_literal: true

require "minitest/autorun"
require_relative "setup_reads"

class SetupReadsTest < Minitest::Test
  def reads(rhs: "shops(:first)", extra: "", body: "@shop.title", type: "::Shop", assertions: false)
    src = <<~RUBY
      class ShopTest
        setup { @shop = #{rhs} }
        #{extra}
        test("one") { #{body} }
      end
    RUBY
    locations = {}
    calls = ResponseRoute.nodes(Prism.parse(src).value).grep(Prism::CallNode).map do |node|
      line, col, name = ResponseRoute.key(node)
      if name == "title"
        msg = node.message_loc
        locations[[line, msg.start_character_column]] =
          { "id" => "shop", "kind" => "Prism::InstanceVariableReadNode", "nullable" => true }
        { "kind" => "no_method", "method_name" => name, "receiver_type" => "(::Shop | nil)",
          "start" => { "line" => line, "column" => col } }
      else
        sep = name == "shops" ? "#" : "."
        target = name == "assert_difference" ? "::ActiveSupport::Testing::Assertions#assert_difference" : "#{SetupReads::BASE}#{sep}#{name}"
        { "kind" => "typed", "receiver_type" => "self", "method_name" => name,
          "start" => { "line" => line, "column" => col }, "return_type" => type,
          "method_decls" => [target] }
      end
    end
    SetupReads.candidates(src, calls, locations, assertions: assertions)
  end

  def test_direct
    assert_equal ["::Shop"], reads.map { _1[:type] }
  end

  def test_assertion_callbacks
    expr = "assert_difference(-> { @shop.title }) { change }"
    refute_empty reads(body: expr, assertions: true)
    assert_empty reads(body: expr)
    refute_empty reads(body: "assert_difference(counter) { @shop.title }", assertions: true)
    assert_empty reads(body: "later { @shop.title }", assertions: true)
    assert_empty reads(body: "assert_difference(counter) { later { @shop.title } }", assertions: true)
  end

  def test_fences
    assert_empty reads(rhs: "shops(:reload)")
    assert_empty reads(rhs: "shops(:one, :two)")
    assert_empty reads(rhs: "shops(name)")
    assert_empty reads(rhs: "other(:one)")
    assert_empty reads(extra: "def clear; @shop = nil; end")
    assert_empty reads(body: "later { @shop.title }")
    assert_empty reads(type: "::OtherShop")
    assert_empty reads(type: "::Shop | nil")
  end
end
