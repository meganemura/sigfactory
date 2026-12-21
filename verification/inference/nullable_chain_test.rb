# frozen_string_literal: true

require "minitest/autorun"
require_relative "nullable_chain"

class NullableChainTest < Minitest::Test
  def setup
    @source = "def items = Store.owner.list.last"
    @calls = %w[owner list last].zip(%w[typed no_method untyped]).map do |name, kind|
      { "method_name" => name, "node" => "send", "kind" => kind,
        "start" => { "line" => 1, "column" => 12 },
        "end" => { "line" => 1, "column" => @source.index(name) + name.size },
        "arguments" => [], "keywords" => {}, "keyword_splats" => [] }
    end
    @calls[0].merge!("return_type" => "(::Owner | nil)", "method_decls" => ["::Store.owner"])
    @calls[1]["receiver_type"] = "(::Owner | nil)"
    @file = { "status" => "typed", "calls" => @calls, "diagnostics" => [{ "code" => "Ruby::NoMethod" }],
              "results" => [{ "start" => { "line" => 1, "column" => 0 }, "method_name" => "items",
                              "class_name" => "::Example", "singleton" => false, "body_type" => "untyped", "returns" => [] }] }
    @contracts = { ["::Owner", "list"] => "::Collection", ["::Collection", "last"] => "::Item?" }
  end

  def run_chain(source = @source, names = ["list"])
    NullableChain.project(source, @file, raises_on_nil: names, contracts: @contracts)
  end

  def test_normal_result_preserves_final_nil_and_original_warning
    before = Marshal.dump(@file)
    assert_equal [["::Example", "items", "::Item?"]], run_chain
    assert_equal before, Marshal.dump(@file)
  end

  def test_missing_evidence
    assert_empty run_chain(@source, [])
    @contracts.delete(["::Owner", "list"])
    assert_empty run_chain
  end

  def test_second_nullable_receiver_needs_its_own_proof
    @contracts[["::Owner", "list"]] = "::Collection?"
    @contracts[["::Collection?", "last"]] = "::Item"
    assert_empty run_chain
  end

  def test_uncertain_reader_and_unrelated_receiver
    @calls.first["chosen_by_untyped"] = true
    assert_empty run_chain
    @calls.first.delete("chosen_by_untyped")
    @calls[1]["receiver_type"] = "(::Other | nil)"
    assert_empty run_chain
  end

  def test_unsupported_control_flow_and_inexact_sites
    assert_empty run_chain(@source + " rescue 1")
    assert_empty run_chain(@source.sub(".list", "&.list"))
    @calls << @calls.first.dup
    assert_empty run_chain
  end
end
