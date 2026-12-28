# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "rbs"

class RenderShopTest < Minitest::Test
  def test_real_parser_recovers_derived_types
    root = File.expand_path("../..", __dir__)
    output, err, status = Open3.capture3("bin/lean-run", "verification/lean/RenderShop.lean", chdir: root)
    assert status.success?, err + output
    expected = [
      "nil | ::Integer",
      "::Integer",
      "::Integer | ::String | nil | bool | ::Symbol | ::Shop::Cart",
      "untyped"
    ]
    parse = ->(text) { RBS::Parser.parse_type(text, require_eof: true) }
    refute_includes output, "sorryAx"
    printed = output.lines(chomp: true).grep(/^RBS /) { _1.delete_prefix("RBS ") }
    assert_equal expected.map(&parse), printed.map(&parse)
  end
end
