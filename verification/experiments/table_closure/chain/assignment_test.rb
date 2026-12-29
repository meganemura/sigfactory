# frozen_string_literal: true

require "minitest/autorun"
require_relative "assignment"
require_relative "tails"

class AssignmentTest < Minitest::Test
  def test_direct_and_indexed_writes
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def title=(value)
          1
        end
        def display = self.title = "tea"
        def price(items) = items[:tea] = 2
        def safe(items) = items&.price = 3
      end
    RUBY
    scan = Chain::Assignment.new
    scan.scan(tree)
    table = scan.build.close
    assert_equal "::String", table.fetch("m:::Shop#display").type
    assert_equal "::Integer", table.fetch("m:::Shop#price").type
    refute table.key?("m:::Shop#safe")
  end

  def test_outer_boundary
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def label(x) = x.title
        def price(x) = compute(x)
        def amount(x) = x ? 1 : unknown
        def display(x) = x
      end
    RUBY
    scan = Chain::Tails.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    groups = scan.classify
    assert_equal Set[:receiver], groups.fetch("m:::Shop#label").first
    assert_equal Set[:argument], groups.fetch("m:::Shop#price").first
    assert_equal Set[:guard], groups.fetch("m:::Shop#amount").first
    refute groups.key?("m:::Shop#display")
  end
end
