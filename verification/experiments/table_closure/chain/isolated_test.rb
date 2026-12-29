# frozen_string_literal: true

require "minitest/autorun"
require_relative "isolated"

class IsolatedTest < Minitest::Test
  def test_visibility_is_separate_from_an_equation
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def label = unknown
        def display = render(label)
        def cost(amount) = amount.price
        def unused(flag:) = 1
      end
    RUBY
    scan = Chain::Isolated.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    result = scan.consumers(tree)
    assert_equal 1, result[:methods][:lexical]
    assert_equal({outside: 1}, result[:arguments])
    assert_equal({direct: 1, absent: 1}, result[:inputs].last)
    assert_equal 2, result[:kinds]["p"]
    assert_equal result[:isolated], result[:kinds].values.sum
  end
end
