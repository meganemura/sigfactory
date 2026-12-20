# frozen_string_literal: true

require_relative "../../test/test_helper"
require "hegel"
require_relative "selection"

class RegistryShapeTest < Minitest::Test
  include Hegel::Syntax::Methods
  include VerifiedGeneration

  def test_shop_rejects_changed_registry_shape
    writer = Observed.new(Shop.facts, Shop.declarations, Shop.outlines, C.shipped)
    files = writer.files
    key = "Comment#decrement"
    before = definitions(files, [key]).fetch(key).fetch(0)
    altered = files.transform_values do |text|
      next text unless text.include?("class ::Comment\n") || text.include?("class ::Comment ")

      text.sub(/(  def decrement: .*?)\?untyped by/, "\\1untyped by")
    end
    after = definitions(altered, [key]).fetch(key).fetch(0)
    assert_equal [before.fetch(0).sub("?untyped by", "untyped by")], after
    refute_equal before, after

    writer.define_singleton_method(:files) { altered }
    error = assert_raises(RuntimeError) { compare(writer) }
    assert_includes error.message, "RegistryShape.checkAll"
  end
end
