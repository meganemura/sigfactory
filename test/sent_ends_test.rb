# frozen_string_literal: true

require "test_helper"
require "sigfactory/ends/sent_ends"

# Which defs send a name every caller writes, and the names those callers give.
class SentEndsTest < Minitest::Test
  S = Sigfactory::SentEnds

  PRICE = <<~RUBY
    class Price
      def net = 100
      def gross = 110
      def currency = "JPY"
      def show(kind) = public_send(kind)
    end
  RUBY

  def names(more) = S.scan({ "price.rb" => PRICE + more }).to_h { [_1.name, _1.names] }

  def test_a_send_takes_the_symbols_every_caller_writes
    assert_equal({ "show" => %w[gross net] }, names("[:net, :gross].each { |kind| Price.new.show(kind) }\n"))
  end

  def test_a_send_takes_string_names_too
    assert_equal({ "show" => %w[currency gross net] }, names(%(["net", "gross", "currency"].each { |kind| Price.new.show(kind) }\n)))
  end

  def test_a_computed_name_leaves_the_send_out
    assert_empty names(%(Price.new.show("gr" + "oss")\n))
  end

  def test_a_name_in_hand_leaves_the_send_out
    assert_empty names("[:net].each { |kind| Price.new.show(kind) }\nPrice.new.method(:show)\n")
  end

  def test_a_default_leaves_the_send_out
    text = PRICE.sub("def show(kind)", "def show(kind = :net)") + "Price.new.show(:net)\n"
    assert_empty S.scan({ "price.rb" => text })
  end

  def test_an_extra_argument_leaves_the_send_out
    assert_empty names("Price.new.show(:net, 1)\n")
  end

  def test_a_subclass_that_defines_the_name_leaves_the_send_out
    assert_empty names("class Sale < Price\n  def net = 1\nend\nPrice.new.show(:net)\n")
  end

  def test_a_changed_string_leaves_the_send_out
    assert_empty names(%(["net"].each { |kind| kind << "x"; Price.new.show(kind) }\n))
  end
end
