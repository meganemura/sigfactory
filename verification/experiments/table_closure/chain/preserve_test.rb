# frozen_string_literal: true

require "minitest/autorun"
require_relative "preserve"

class PreserveTest < Minitest::Test
  def test_no_escapes_or_missing_blocks
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def ok(x) = x.tap { audit }
        def early(x) = x.tap { break 1 }
        def enum(x) = x.each
        def safe(x) = x&.freeze
        def nested(x) = x.each { audit }.freeze
      end
    RUBY
    scan = Chain::Preserve.new.initialize_mode(Chain::Preserve::IDENTITY)
    scan.scan(tree)
    graph = scan.build
    table = graph.close(%w[ok early enum safe nested].to_h { |m| ["p:::Shop##{m}(x)", "::String"] })
    assert_equal "::String", table.fetch("m:::Shop#ok").type
    refute table.key?("m:::Shop#early")
    refute table.key?("m:::Shop#enum")
    refute table.key?("m:::Shop#safe")
    answer = table.fetch("m:::Shop#nested")
    assert_includes answer.requires, :returns_receiver_each
    assert_includes answer.requires, :returns_receiver_freeze
  end
end
