# frozen_string_literal: true

# The rows of the variables that a class or a module holds itself
# (ClassState), from texts and writes alone. test/probes/class-state holds
# whole projects.

require "minitest/autorun"
require_relative "../lib/sigfactory"
require_relative "../lib/sigfactory/class_state"

class ClassStateTest < Minitest::Test
  ClassState = Sigfactory::ClassState
  Results = Sigfactory::Results
  Receivers = Sigfactory::Receivers

  NO_SETS = [{}, nil, {}].freeze

  def row(owner, name = "@x", type: nil) = Results::Variable.new(owner:, name:, type:, reason: type ? nil : "outside")

  def write(line, type, owner: "::Crate", singleton: true, within: "start", name: "@x")
    Results::Assignment.new(path: "a.rb", line:, owner:, name:, type:, within:, singleton:)
  end

  def decided(text, writes, sets: [NO_SETS], any_writer: false, name: "@x")
    ClassState.decide([row("::Crate", name)], writes, ClassState.scan({ "a.rb" => text }), sets:, any_writer:).first
  end

  def test_the_defs_that_run_on_the_class_around_them
    {
      "class Crate\n  def self.start = @x = 1\nend\n" => 2,
      "module Crate\n  def self.start = @x = 1\nend\n" => 2,
      "class Crate\n  class << self\n    def start = @x = 1\n  end\nend\n" => 3,
      "class Crate\n  class << self\n    private def start = @x ||= 1\n  end\nend\n" => 3,
      "class Crate\n  private_class_method def self.start = @x = 1\nend\n" => 2
    }.each do |text, line|
      found = decided(text, [write(line, "::Integer")])
      assert_equal ["self.@x", "::Integer | nil"], [found.name, found.type], text
    end
  end

  def test_any_other_place_of_a_write_keeps_the_row
    [
      "class Crate\n  @x = 1\nend\n",
      "class Crate\n  def start = @x = 1\nend\n",
      "def Crate.start\n  @x = 1\nend\n",
      "class << Crate\n  def start = @x = 1\nend\n",
      "Crate.class_eval do\n  def self.start = @x = 1\nend\n",
      "class Crate\n  def self.arm\n    def start = @x = 1\n  end\nend\n",
      "class Crate\n  def arm\n    class << self\n      def start = @x = 1\n    end\n  end\nend\n"
    ].each do |text|
      line = text.lines.index { _1.include?("@x") } + 1
      assert_equal row("::Crate"), decided(text, [write(line, "::Integer")]), text
    end
  end

  OWN = "class Crate\n  def self.start = @x = 1\nend\n"

  def test_a_name_that_the_texts_write_in_another_way_keeps_the_row
    one = [write(2, "::Integer")]
    assert_equal "::Integer | nil", decided(OWN, one).type
    ["attr_writer :x\n", "send(:attr_accessor, \"x\")\n", "remove_instance_variable(:@x)\n", "%w[x y]\n", "@x = 2\n"].each do |more|
      assert_nil decided(OWN + more, one).type, more
    end
    assert_nil decided(OWN, one, any_writer: true).type
    assert_nil decided(OWN, one, sets: [[{ "@x" => "a.rb:9" }, nil, {}]]).type
    assert_nil decided(OWN, one, sets: [NO_SETS, [{}, "a.rb:9", {}]]).type
    assert_nil decided(OWN, one, sets: [[{}, nil, { ["::Box", nil] => "a.rb:9" }]]).type
    assert_nil decided(OWN, one, sets: [[{}, nil, { ["::Box", "@x"] => "a.rb:9" }]]).type
    assert_equal "::Integer | nil", decided(OWN, one, sets: [[{ "@y" => "a.rb:9" }, nil, { ["::Box", "@z"] => "a.rb:9" }]]).type
  end

  # The checker's writes and the text's are the same ones, on one owner.
  def test_a_write_that_only_one_side_shows_keeps_the_row
    assert_nil decided(OWN, []).type
    assert_nil decided(OWN, [write(2, "::Integer"), write(7, "::String")]).type
    assert_nil decided(OWN, [write(2, "::Integer"), write(2, "::String", owner: "::Lid")]).type
    assert_nil decided(OWN, [write(2, "::Integer", singleton: false)]).type
  end

  def test_an_untyped_write_keeps_its_reason_on_the_class_s_own_row
    found = decided(OWN, [write(2, "untyped")])
    assert_equal "self.@x", found.name
    assert_nil found.type
    assert_match(/the value written at a\.rb:2 is untyped/, found.reason)
  end

  def test_the_names_that_libraries_keep_on_a_class_keep_the_row
    ["@_x", "@parent_name"].each do |name|
      assert_nil decided(OWN.sub("@x", name), [write(2, "::Integer", name:)], name:).type, name
    end
  end

  def test_a_collection_that_a_class_keeps_stays_untyped
    ["::Array[::Integer]", "::Hash[::Symbol, untyped]", "[::Integer, ::String]"].each do |type|
      row = decided(OWN, [write(2, type)])
      assert_nil row.type, type
      assert_match(/holds a collection/, row.reason)
    end
    assert_equal "::Array[untyped] | nil", decided(OWN, [write(2, "::Array[untyped]")]).type
  end

  def test_a_class_below_one_of_a_library_keeps_the_row
    ours = { "Crate" => "Box", "Box" => nil }
    [
      [ours, {}, true],
      [ours, { "Box" => ["Comparable"] }, true],
      [ours, { "Box" => ["Kept"] }, true],
      [ours, { "Box" => ["ActiveModel::Model"] }, false],
      [{ "Crate" => "ActiveRecord::Base" }, {}, false]
    ].each do |parents, mixins, typed|
      hierarchy = Sigfactory::Receivers.hierarchy(parents:, modules: Set["Kept"], mixins:)
      row = ClassState.decide([row("::Crate")], [write(2, "::Integer")], ClassState.scan({ "a.rb" => OWN }), sets: [NO_SETS], any_writer: false, hierarchy:).first
      assert_equal typed, !row.type.nil?, [parents, mixins].inspect
    end
  end

  def test_a_template_that_names_the_variable_keeps_the_row
    scan = ClassState.scan({ "a.rb" => OWN }, raw: ["<% Crate.instance_exec { @x = 's' } %>"])
    assert_nil ClassState.decide([row("::Crate")], [write(2, "::Integer")], scan, sets: [NO_SETS], any_writer: false).first.type
  end

  def test_a_write_on_a_class_reaches_what_a_class_answers_as_an_object
    parents = { "Crate" => nil, "Box" => nil, "Kind" => "Module" }
    hierarchy = Receivers::Hierarchy.new(parents:, modules: Set["Sets", "Apart"], mixins: { "Box" => ["Apart"] }, hosts: { "Sets" => ["Crate"], "Apart" => ["Box"] },
                                         closed: Set["Crate", "Box", "Kind"], open: Set.new, below: Receivers.below(parents), views: Set.new, lineages: {})
    reached = ->(owner, writes) { ClassState.reached([row(owner, type: "::String")], writes, hierarchy).first.type.nil? }
    ["::Object", "::Module", "::Class", "::Kind", "::Sets", "::Unknown"].each { assert reached.(_1, [write(2, "::Integer")]), _1 }
    assert reached.("::Module", [write(2, "::Integer", singleton: false, within: nil)])
    ["::Box", "::Apart"].each { refute reached.(_1, [write(2, "::Integer")]), _1 }
    refute reached.("::Module", [write(2, "::Integer", name: "@y")])
    refute reached.("::Module", [write(2, "::Integer", singleton: false)])
  end

  def test_a_writer_by_any_name_counts_where_its_methods_run_on_a_class
    parents = { "Box" => nil, "Lid" => "Box", "Kind" => "Module", "Far" => "Away" }
    hierarchy = Receivers::Hierarchy.new(parents:, modules: Set["Sets"], mixins: {}, hosts: {}, closed: Set.new, open: Set.new, below: Receivers.below(parents), views: Set.new, lineages: {})
    ["::Sets", "::Kind", "::Far", "::Unknown", "::Object", "::BasicObject", "::Module", "::Class"].each { assert ClassState.on_classes?(hierarchy, _1), _1 }
    ["::Box", "::Lid"].each { refute ClassState.on_classes?(hierarchy, _1), _1 }
    made = [{}, nil, { ["::Box", nil] => "a.rb:1", ["::Kind", nil] => "a.rb:2", ["::Box", "@x"] => "a.rb:3" }]
    assert_equal [["::Kind", nil], ["::Box", "@x"]], ClassState.landing(hierarchy, made).last.keys
  end
end
