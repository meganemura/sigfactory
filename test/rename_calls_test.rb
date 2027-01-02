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

  def test_what_a_call_is_past_nil_stands_beside_its_plain_reading
    label = entry(10, "(::Order | nil)").merge("method_name" => "label")
    size = entry(15, "::String")
    length = entry(20, "::String").merge("method_name" => "length")
    plain = file(label.except("method_decls").merge("kind" => "no_method"), size.except("method_decls").merge("kind" => "untyped", "receiver_type" => "untyped"), length)
    told = file(label.merge("method_decls" => ["::NilClass#label", "::Order#label"]), size, length.merge("receiver_type" => "::Other"))
    first, second, third = Sigfactory::RenameCalls.past_nil(plain, told, Set["label"]).fetch("calls")
    assert_equal "no_method", first.fetch("kind")
    assert_equal ["typed", "(::Order | nil)", ["::Order#label"], true], first.fetch("past_nil").values_at("kind", "receiver_type", "method_decls", "raises_on_nil")
    assert_equal ["untyped", ["::String#size"]], [second.fetch("kind"), second.fetch("past_nil").fetch("method_decls")]
    refute second.fetch("past_nil").key?("raises_on_nil")
    refute third.key?("past_nil"), "the plain reading has a type"
    unread = { "path" => "app/view.rb", "status" => "unread" }
    assert_equal unread, Sigfactory::RenameCalls.past_nil(unread, told, Set["label"])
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
