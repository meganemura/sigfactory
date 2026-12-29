# frozen_string_literal: true

require "minitest/autorun"
require_relative "permit"

class PermitTest < Minitest::Test
  def test_receiver_paths_are_distinct
    scan = Chain::Permit.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def title = params.permit(:title)
        def item = params.require(:item).permit(:label)
        def price(x) = x.permit(:price)
        def display = title
        def safe = params&.permit(:title)
      end
    RUBY
    scan.build
    assert_equal({inputs: 3, sites: 3, paths: {params: 1, required: 1, other: 1}, full: 4, pure: 4}, scan.report)
  end

  def test_unrecognized_source_is_rejected
    assert_raises(KeyError) { Chain::Permit.audit(".", __FILE__) }
  end
end
