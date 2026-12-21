# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_tokens"

class ReceiverTokensTest < Minitest::Test
  def inventory(source)
    ReceiverTokens.inventory(source, source.byteindex("xs ="), source.byteindex("xs.each"))
  end

  def test_nested_separators_and_byte_offsets
    source = <<~'RUBY'
      # 雪
      xs = [:same, {k: "#{f(1, 2)}"}, # :ignored
            :same, {}]
      xs.push(k: 1) if flag
      xs.each { |x| x }
    RUBY
    expected = [[:symbol, source.byteindex(":same")], [:hash, source.byteindex("{k:")],
                [:symbol, source.byterindex(":same")], [:hash, source.byteindex("{}")]]
    assert_equal [expected, [[:hash, source.byteindex("k: 1")]]], inventory(source)
  end

  def test_unsupported_forms
    ["xs = [*args]", "xs = [:x]; alias_ref = xs", "xs = []; xs.push(:unknown)",
     "xs = []; xs.push(**opts)"].each do |prefix|
      assert_nil inventory("#{prefix}; xs.each { |x| x }")
    end
  end
end
