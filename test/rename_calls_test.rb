# frozen_string_literal: true

require "test_helper"
require "sigfactory/checker/rename_calls"

class RenameCallsTest < Minitest::Test
  def entry(last, type)
    { "start" => { "line" => 1, "column" => 1 }, "end" => { "line" => 1, "column" => last },
      "node" => "send", "method_name" => "size", "kind" => "typed", "receiver_type" => type,
      "method_decls" => ["#{type}#size"], "return_type" => "::Integer" }
  end

  def file(*calls)
    { "path" => "app/view.rb", "status" => "typed", "calls" => calls }
  end

  def test_nil_leaves_a_call_that_raises_on_it
    call = entry(10, "(::Order | nil)").merge("method_name" => "label", "method_decls" => ["::NilClass#label", "::Order#label"])
    size = entry(15, "(::Shelf | nil)").merge("method_decls" => ["::NilClass#size", "::Shelf#size"])
    read = Sigfactory::RenameCalls.without_nil(file(call, size), Set["label"]).fetch("calls")
    assert_equal [["::Order#label"], ["::NilClass#size", "::Shelf#size"]], read.map { _1.fetch("method_decls") }
    unread = { "path" => "app/view.rb", "status" => "unread" }
    assert_equal unread, Sigfactory::RenameCalls.without_nil(unread, Set["label"])
  end

  def test_each_call_of_a_chain_needs_its_own_agreement
    list = entry(10, "::Array")
    size = entry(15, "::Integer")
    usual = file(list, size)
    exact = file(size, entry(10, "::String"))
    first, last = Sigfactory::RenameCalls.agreed(usual, exact).fetch("calls")
    assert_equal "untyped", first.fetch("kind")
    refute first.key?("method_decls")
    assert_equal size, last
    assert_equal "typed", list.fetch("kind")
  end

  def test_a_shared_declaration_does_not_settle_an_overloaded_result
    pick = entry(10, "::Shelf").merge("method_name" => "pick", "method_decls" => ["::Shelf#pick"], "return_type" => "::Parcel")
    other = pick.merge("return_type" => "::Order")
    call = Sigfactory::RenameCalls.agreed(file(pick), file(other)).fetch("calls").first
    assert_equal ["::Shelf#pick"], call.fetch("method_decls")
    assert_equal "untyped", call.fetch("return_type")
  end

  def test_neither_reading_can_settle_a_call_left_out_of_the_other
    list = entry(10, "::Array")
    size = entry(15, "::Integer")
    calls = Sigfactory::RenameCalls.agreed(file(list), file(size)).fetch("calls")
    assert_equal %w[untyped untyped], calls.map { _1["kind"] }
    refute calls.any? { _1.key?("method_decls") }
    unread = file.merge("status" => "unread")
    assert_equal "unread", Sigfactory::RenameCalls.agreed(file(list), unread)["status"]
    assert_equal unread, Sigfactory::RenameCalls.agreed(unread, file(list))
  end
end
