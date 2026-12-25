# frozen_string_literal: true

require "test_helper"
require "sigfactory/normalizers"

# What a block of `normalizes` gives for a String, by its text.
class NormalizersTest < Minitest::Test
  def given(block, handed_nil: false)
    reading = Sigfactory::Normalizers.read("class Buyer\n  normalizes :email, with: #{block}\nend\n", 2, handed_nil:)
    reading && (reading.nilable ? "String?" : "String")
  end

  def test_a_chain_of_text_gives_a_string
    ["-> { it.strip.downcase }", "->(email) { email.strip.downcase }", "-> { _1.gsub(/ /, \"\") }", "->(one) { one.gsub(/a/) { \"b\" } }", "proc { |one| one.tr(\"a\", \"b\") }",
     "->(one) { one }", "->(one) { one.presence.to_s }", "->(one) { one.first(30).strip }"].each { |block| assert_equal "String", given(block), block }
    ["-> { it.presence }", "->(one) { one.strip.presence }", "->(one) { one.presence&.strip }", "->(one) { one.presence.itself }"].each { |block| assert_equal "String?", given(block), block }
  end

  def test_a_nil_that_is_handed_to_the_block
    assert_equal "String", given("->(one) { one.to_s }", handed_nil: true)
    assert_equal "String", given("->(one) { one.strip }", handed_nil: true)
    assert_equal "String?", given("->(one) { one }", handed_nil: true)
    assert_equal "String?", given("->(one) { one&.strip }", handed_nil: true)
  end

  def test_what_the_text_does_not_show_to_be_a_string
    ["-> { it.to_sym }", "->(one) { one.length }", "->(one) { one.gsub(/a/) }", "->(one) { one.strip; 1 }", "->(one) { one.empty? ? nil : one }", "->(one) { clean(one) }", "->(one) { Cleaner.new.strip }",
     "->(one, two = 1) { one.strip }", "->(one) { one[0] }", "->(one) { two = one; two.strip }", "->((one, two)) { one.strip }", "->(one) { one.each_char.first }", "Cleaner", "->(one) { one.strip }, if: -> { 1 }",
     "->(one) { }", "[1].map { ->(one) { one.to_sym } }.first"].each { |block| assert_nil given(block), block }
  end
end
