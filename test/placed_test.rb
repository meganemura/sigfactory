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

  def test_a_def_on_one_object_writes_on_an_object_no_text_shows
    ["def crate.poke = @x = 's'\n", "class << crate\n  def poke = @x = 's'\nend\n"].each do |write|
      assert_includes scan("#{CRATE}crate = Crate.new\n#{write}").loose, "@x", write
    end
  end

  def test_a_template_writes_elsewhere_only_in_a_block_it_hands_on
    assert_empty scan(CRATE, templates: { "a.erb" => "@x = 1; rows.each { @x = 2 }" }).loose
    assert_equal ["@x"], scan(CRATE, templates: { "a.erb" => "Crate.instance_exec { @x = 's' }" }).loose.keys
  end

  def test_a_link_that_is_not_settled_is_a_link_to_anything
    hierarchy = Receivers.hierarchy(parents: { "Crate" => nil, "Box" => "Crate" }, modules: Set.new, mixins: {})
    loosened = Placed.loosened(hierarchy, Placed::Scan.new(loose: {}, mixed: [], unsettled: { "Box" => "a.rb:1" }, apart: Set.new), Set.new)
    assert_equal ["Crate"], loosened.parents.keys
  end
end
