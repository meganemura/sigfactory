# frozen_string_literal: true

require "test_helper"
require "sigfactory/needs"
require "sigfactory/plain_hashes"

# Whether a read of a hash asks its key for what every object answers alone.
class PlainHashesTest < Minitest::Test
  def reads?(call, texts, replaced: [])
    node = Prism.parse(call).value.statements.body.first
    Sigfactory::PlainHashes.new({ "a.rb" => texts }, ->(name) { replaced.include?(name) }).reads?(node)
  end

  HELD = "class Cart\n  RATES = { \"a\" => 1 }.freeze\n  BY_NAME = %w[a b].index_by(&:to_s)\n  ALL = [1, 2].freeze\n  INDEX = ALL.group_by(&:to_s).freeze\nend\n"

  def test_a_key_that_is_looked_up
    ["RATES[key]", "Cart::RATES[key]", "RATES.fetch(key, 1)", "RATES.key?(key)", "BY_NAME[key]", "Cart::INDEX[key]", "{ a: 1 }[key]", "(RATES)[key]", "RATES.dig(key)"].each { |call| assert reads?(call, HELD), call }
    # A block gets the key, the second name of dig goes to what was found, and
    # nothing is known of the others.
    ["RATES.fetch(key)", "RATES.fetch(key) { _1.size }", "RATES.dig(key, 1)", "RATES.delete(key)", "OTHER[key]", "rates[key]", "@rates[key]", "RATES.to_a[key]", "RATES[key, 1]", "Money::RATES[key]"].each { |call| refute reads?(call, HELD), call }
  end

  # A hash with a block of its own hands it the key.
  def test_a_constant_that_may_hold_another_hash
    [
      "RATES = Hash.new { |hash, key| hash[key] = key.size }", "RATES = load", "RATES = { **more }", "RATES ||= {}", "RATES, B = {}, 1", "class RATES\nend", "Cart::RATES = load",
      "Cart.const_set(:RATES, load)", "Cart.const_set(name, load)", "Cart::RATES.default_proc = proc { _2.size }", "RATES = { a: 1 }.merge(more)", "RATES = books.index_by(&:id)"
    ].each { |text| refute reads?("RATES[key]", "#{HELD}#{text}\n"), text }
    assert reads?("RATES[key]", "#{HELD}class Other\n  RATES = {}\nend\nRATES == 1\n")
  end

  # A BasicObject has no hash, so the parameter is written as one that has.
  def test_what_a_key_is_asked_for
    needs = Sigfactory::Needs.new({ "q.rb" => "class Q\n  def rate(key, other) = RATES[key] + OTHERS[other]\nend\n" }, ->(_, _) { [] }, looks: ->(call) { call.receiver&.slice == "RATES" })
    assert_equal ["hash"], needs.some("::Q#rate", 0).to_h.values.flat_map(&:to_a).uniq
    assert_empty needs.some("::Q#rate", 1).to_h.values.flat_map(&:to_a)
  end

  def test_a_name_that_the_app_gives_a_method_of_its_own
    refute reads?("RATES[key]", HELD, replaced: [:[]])
    refute reads?("RATES[key]", HELD, replaced: [:freeze])
    refute reads?("BY_NAME[key]", HELD, replaced: [:index_by])
  end
end
