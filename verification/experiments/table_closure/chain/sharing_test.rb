# frozen_string_literal: true

require "minitest/autorun"
require_relative "sharing"

class SharingTest < Minitest::Test
  def test_name_sharing_and_equal_consumers
    scanner = Chain::Contracts.new(:origin).initialize_mode([:branch])
    scanner.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def display(a, b) = ready ? a.title : b.label
        def receipt(c) = c.title
      end
    RUBY
    scanner.build
    model = Chain::Sharing.new(scanner)
    assert_equal 3, model.measure(:origin)[:required]
    assert_equal 2, model.measure(:shape)[:affected]
    assert_equal 2, model.measure(:support)[:required]
    assert_equal 0, model.measure(:support)[:added]
    assert_equal 3, model.measure(:support_shape)[:required]
    assert_equal 1, model.measure(:profile)[:joint]
  end
end
