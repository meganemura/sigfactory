# frozen_string_literal: true

require "test_helper"
require "sigfactory/workspace"

# Which links and writes a text does not settle. The run-time side is
# test/probes/write-places.
class PlacedTest < Minitest::Test
  Placed = Sigfactory::Placed
  Receivers = Sigfactory::Receivers

  CRATE = "class Crate\n  def initialize = @x = 1\nend\n"

  def scan(text, parents: { "Crate" => nil }, modules: Set.new, mixins: {}, templates: {})
    Placed.scan({ "a.rb" => text }, Receivers.hierarchy(parents:, modules:, mixins:), second: Set.new, templates:)
  end

  def test_a_plain_text_settles_all
    found = scan("#{CRATE}module Kept; end\nclass Box < Crate\n  include Kept\nend\n",
      parents: { "Crate" => nil, "Box" => "Crate" }, modules: Set["Kept"], mixins: { "Box" => ["Kept"] })
    assert_empty found.loose
    assert_empty found.mixed
    assert_empty found.unsettled
    assert_empty found.apart
  end

  def test_a_superclass_in_a_statement_that_may_not_run_is_not_settled
    found = scan("#{CRATE}if ARGV.empty?\n  class Box < Crate\n  end\nend\n", parents: { "Crate" => nil, "Box" => "Crate" })
    assert_equal ["Box"], found.unsettled.keys
  end

  def test_a_module_under_a_second_name_and_what_const_missing_gives_are_not_settled
    texts = { "a.rb" => "#{CRATE}module Kept; end\nHeld = Kept\nmodule Held; end\n" }
    hierarchy = Receivers.hierarchy(parents: { "Crate" => nil }, modules: Set["Kept", "Held"], mixins: { "Crate" => ["Kept"] })
    assert_equal ["Held"], Placed.scan(texts, hierarchy, second: Set["Held"]).mixed.map(&:first)
    assert_empty Placed.scan(texts, hierarchy, second: Set["Held"], booted: Set["Held"]).mixed

    mixing = "class Box < Crate\n  include Lost\nend\n"
    parents = { "Crate" => nil, "Box" => "Crate" }
    assert_empty scan("#{CRATE}#{mixing}", parents:).mixed
    found = scan("#{CRATE}#{mixing}def Object.const_missing(name) = Crate\n", parents:)
    assert_equal [nil], found.mixed.map(&:first)
    assert_empty found.unsettled
  end

  def test_a_literal_can_spell_the_missing_constant_hook_with_escapes
    parents = { "Crate" => nil, "Box" => "Crate" }
    body = "#{CRATE}class Box < Crate\n  include Lost\nend\n"
    ['"const_\x6dissing"', ':"const_missin\147"', '%Q{\u0063onst_missing}'].each do |literal|
      text = "#{body}Object.define_singleton_method(#{literal}) { |_| Crate }\n"
      assert_equal [nil], scan(text, parents:).mixed.map(&:first), literal
    end
    assert_empty scan(body + 'other = "\xff"', parents:).mixed
    assert_empty scan(body + 'other = "const_\x6diss"', parents:).mixed
  end

  def test_a_def_on_one_object_writes_on_an_object_no_text_shows
    ["def crate.poke = @x = 's'\n", "class << crate\n  def poke = @x = 's'\nend\n"].each do |write|
      assert_includes scan("#{CRATE}crate = Crate.new\n#{write}").loose, "@x", write
    end
  end

  def test_a_template_writes_elsewhere_only_in_a_block_it_hands_on
    assert_empty scan(CRATE, templates: { "a.erb" => "@x = 1; rows.each { @x = 2 }" }).loose
    assert_equal ["@x"], scan(CRATE, templates: { "a.erb" => "Crate.instance_exec { @x = 's' }" }).loose.keys
  end

  def test_a_module_and_the_classes_that_hold_it_give_a_variable_one_type
    hierarchy = Receivers.hierarchy(parents: { "Crate" => nil, "Barrel" => "Crate", "Shelf" => nil }, modules: Set["Marked"], mixins: { "Crate" => ["Marked"] })
    types = lambda do |rows|
      Placed.agreed(rows.map { |owner, type| Sigfactory::Results::Variable.new(owner: "::#{owner}", name: "@x", type:, reason: nil) }, hierarchy).map(&:type)
    end
    assert_equal ["::Integer | nil", "nil | ::Integer"], types.({ "Marked" => "::Integer | nil", "Crate" => "nil | ::Integer" })
    assert_equal [nil, "::Integer"], types.({ "Marked" => "::Integer | nil", "Crate" => "::Integer" })
    # A class below one that holds the module has it among its ancestors.
    assert_equal [nil, "::Integer"], types.({ "Marked" => "::Integer | nil", "Barrel" => "::Integer" })
    assert_equal ["::Integer | nil", "::String"], types.({ "Marked" => "::Integer | nil", "Shelf" => "::String" })
    assert_equal ["::Integer", nil], types.({ "Marked" => "::Integer", "Crate" => nil })
  end

  def test_a_write_with_no_place_adds_its_type_or_takes_the_type_away
    found = scan("#{CRATE}crate = Crate.new\ndef crate.poke = @x = 's'\n")
    hierarchy = Receivers.hierarchy(parents: { "Crate" => nil }, modules: Set.new, mixins: {})
    settled = lambda do |held, writes|
      row = Sigfactory::Results::Variable.new(owner: "::Crate", name: "@x", type: held, reason: nil)
      Placed.settle([row], writes.map { ["Crate", "@x", "a.rb:5", _1] }, hierarchy, found).first.type
    end
    assert_equal "::Integer | ::String", settled.("::Integer", ["::String"])
    assert_equal "::Integer | ::String", settled.("::Integer | ::String", ["(::Integer | ::String)"])
    assert_equal "::Integer | ::String | nil", settled.("::Integer", ["::String | nil"])
    ["untyped", nil, "self", "::Array[::String]", "top", "::Integer | untyped"].each { assert_nil settled.("::Integer", [_1]), _1.inspect }
    assert_nil settled.("::Integer", []), "the checker reports no write there"
    assert_nil settled.("::Integer", ["::String", "::String"]), "the checker reports two where the text has one"
  end

  def test_a_link_that_is_not_settled_is_a_link_to_anything
    hierarchy = Receivers.hierarchy(parents: { "Crate" => nil, "Box" => "Crate" }, modules: Set.new, mixins: {})
    loosened = Placed.loosened(hierarchy, Placed::Scan.new(loose: {}, mixed: [], unsettled: { "Box" => "a.rb:1" }, apart: Set.new), Set.new)
    assert_equal ["Crate"], loosened.parents.keys
  end
end
