# frozen_string_literal: true

require "test_helper"

# `find` gives an Array for an Array of ids. A model whose key has no type
# has to say so too: an untyped id would take the Array as one id.
class UntypedKeyFindTest < Minitest::Test
  def finds(primary_key)
    facts = Shop.facts.with(models: Shop.facts.models.map { _1.name == "Coupon" ? _1.with(primary_key: primary_key) : _1 })
    text = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines).fetch("coupon.rbs")
    RBS::Parser.parse_signature(text)
    text.scan(/^  def (?:self\.)?find: (.*(?:\n +\|.*)*)/).map { |(overloads)| overloads.split(/\n +\| /) }
  end

  def test_a_key_with_no_type_tells_one_id_from_a_list
    finds = finds("key_of_no_type")
    assert_equal 4, finds.size
    finds.each do |overloads|
      assert_equal ["((::Integer | ::String) id) -> ::Coupon", "(::Array[untyped] ids) -> ::Array[::Coupon]",
                    "(untyped, untyped, *untyped) -> ::Array[::Coupon]", "(untyped id) -> untyped"], overloads.first(4)
    end
  end

  # An Array of two values is one id there, and an Array of Arrays several.
  def test_a_key_of_two_columns_or_none_leaves_find_untyped
    [%w[code percent], nil].each do |key|
      finds(key).each { assert_equal "(*untyped) -> untyped", _1.first }
    end
  end
end
