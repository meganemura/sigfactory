# frozen_string_literal: true

require "minitest/autorun"
require_relative "contracts"

class ContractsTest < Minitest::Test
  def measure(code, mode)
    tree = Prism.parse(code)
    assert tree.success?
    scan = Chain::Contracts.new(mode).initialize_mode([:branch])
    scan.scan(tree.value)
    scan.build
    scan.measure
  end

  def test_joint_support
    code = <<~RUBY
      class Shop
        def label(a, b) = ready ? a.title : b.title
        def display = label(one, two)
      end
    RUBY
    split = measure(code, :origin)
    assert_equal 2, split[:joint_only]
    assert_equal({2 => 2}, split[:widths])
    assert_equal 2, split[:required]
    assert_equal({0 => 2}, split[:individual])
    shared = measure(code, :shape)
    assert_equal 0, shared[:joint_only]
    assert_equal 1, shared[:required]
    assert_equal({2 => 1}, shared[:individual])
  end

  def test_unreachable_contract
    m = measure("class Shop; def price(x) = ready ? x.total : missing; end", :origin)
    assert_equal 1, m[:groups]
    assert_equal 0, m[:required]
    assert_equal 0, m[:together]
  end
end
