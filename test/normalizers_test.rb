# frozen_string_literal: true

require "test_helper"
require "sigfactory/normalizers"
require "sigfactory/redefined"
require "sigfactory/closed_world"

# What a block of `normalizes` gives for a String, by its text.
class NormalizersTest < Minitest::Test
  def given(block, handed_nil: false)
    reading = Sigfactory::Normalizers.read("class Buyer\n  normalizes :email, with: #{block}\nend\n", 2, handed_nil:)
    reading && (reading.nilable ? "String?" : "String")
  end

  def test_a_chain_of_text_gives_a_string
    ["-> { it.strip.downcase }", "->(email) { email.strip.downcase }", "-> { _1.gsub(/ /, \"\") }", "->(one) { one.gsub(/a/) { \"b\" } }", "->(one) { one.tr(\"a\", \"b\") }", "->(one) { one.sub(/a/, { \"a\" => \"b\" }) }", "->(one) { one.gsub(/a/) { raise \"x\" } }",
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

  # A block that leaves early, a replacement that the text does not give, and a
  # value that is no lambda written there.
  def test_a_way_past_the_chain
    ["->(one) { one.gsub(/a/) { return 5 } }", "->(one) { one.gsub(/a/) { break 5 } }", "->(one) { one.delete((return 5 if true)) }", "->(one) { one.tr(\"a\", (next 5 if true)) }",
     "->(one) { one.sub(/a/) { [1].each { return 5 }; \"\" } }", "->(one) { one.truncate(1, omission: (return 5)) }", "->(one) { one.gsub(/a/, &nil) }", "->(one) { one.gsub(/a/, &block) }",
     "->(one) { one.gsub(*[/a/], **{}) }", "->(one) { one.sub(/a/, *more) }", "proc { |one| one.strip }", "lambda { |one| one.strip }", "method(:size).to_proc", "STRIP",
     "->(one) { one.strip }.curry", "->(one) { one.strip }\n  class_eval(\"normalizes :email, with: ->(one) { one.size }\", __FILE__, __LINE__ - 1)"].each { |block| assert_nil given(block), block }
    line = "  normalizes :email, with: ->(one) { one.strip }\n"
    read = ->(text) { Sigfactory::Normalizers.read(text, text.lines.index(line) + 1, handed_nil: false) }
    refute_nil read.("module Short\nend\nclass Buyer\n#{line}end\n")
    assert_nil read.("module Short\n  refine(String) { def strip = 5 }\nend\nusing Short\nclass Buyer\n#{line}end\n")
    assert_nil Sigfactory::Normalizers.read("class Buyer\n  def self.size(one) = [one].each { it.strip }.size\nend\n", 2, handed_nil: false)
  end

  # The blocks that a later body of a String's method reaches.
  def test_a_method_of_the_chain_that_a_text_gives_another_body
    buyer = "class Buyer\n  normalizes :email, \"name\", with: ->(one) { one.strip.swapcase }\n  normalizes :note, with: ->(one) { one.squish }\n  normalizes(*names, with: -> { it.swapcase })\nend\n"
    replaced = lambda do |text|
      files = { "buyer.rb" => buyer, "late.rb" => text }
      Sigfactory::Normalizers.replaced(files, Sigfactory::Redefined.definitions(files)).map { |_, offset| buyer.byteslice(0, offset).count("\n") + 1 }
    end
    ["String.define_method(:swapcase) { 5 }", "String.prepend(Five)\nmodule Five\n  def swapcase = 5\nend", "class String\n  alias swapcase size\nend", "one.define_singleton_method(:swapcase) { 5 }",
     "Comparable.define_method(:swapcase) { 5 }"].each { |text| assert_equal [2, 4], replaced.(text), text }
    assert_equal [2, 3, 4], replaced.("String.prepend(extra)")
    ["class Buyer\n  def swapcase = 5\nend", "String.define_method(:size) { 5 }"].each { |text| assert_empty replaced.(text), text }
  end
end
