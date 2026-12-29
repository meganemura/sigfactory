# frozen_string_literal: true

require "minitest/autorun"
require_relative "rename"

class RenameTest < Minitest::Test
  def test_control_keeps_the_old_declaration
    text = <<~RBS
      class ::Shop
        def close?: () -> bool
                  | (String reason) -> bool
        def self.close?: () -> bool
        private def helper: () -> bool
      end
    RBS
    keys = [%w[Shop close?], %w[Shop helper]].to_set
    changed, used = Rename.edited(text, keys, preserve: false)
    assert_equal [%w[Shop close?]], used
    assert_equal text.sub("def close?", "def shop_revision_close?"), changed
    control, = Rename.edited(text, keys, preserve: true)
    assert_includes control, "def close?:"
    assert_includes control, "def shop_revision_close?:"
    assert_equal 2, control.scan("String reason").size
  end

  def test_reject_interface_untyped_and_ambiguous
    call = { "kind" => "typed", "receiver" => { "node" => "send" }, "receiver_type" => "::Shop",
             "method_name" => "close?", "method_decls" => ["::Shop#close?"],
             "start" => { "line" => 4 }, "end" => { "line" => 4 } }
    cases = [call, call.merge("receiver_type" => "::_Shop"), call.merge("kind" => "untyped"),
             call.merge("method_decls" => ["::Shop#close?", "::Other#close?"]), call.merge("receiver" => nil)]
    files = [{ "path" => "test/shop.rb", "status" => "typed", "calls" => cases }]
    assert_equal({ %w[Shop close?] => [["test/shop.rb", 4]] }, TestPairs.uses(files))
  end
end
