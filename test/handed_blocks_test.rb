# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/data_members"
require "sigfactory/names/library_modules"

# A block or a module that a user of the project passes to a method is code
# from outside (ClosedWorld::OUTSIDE), so for the types from bodies a place
# that runs one is no definition. Each block and each module that the texts
# hold counts by itself, as one that may run on any object.
class HandedBlocksTest < Minitest::Test
  BOX = "class Box\n  def x = 1\nend\n"
  RUNS = "module Desk\n  def self.on(one, &block) = one.instance_exec(&block)\n  def self.open(kind, &block) = kind.class_exec(&block)\n  def self.step(&block) = (@steps ||= []) << block\n  def self.mix(one, given) = one.extend(given)\nend\n"

  def places(text, more = {}) = Sigfactory::Redefined.from_bodies { Sigfactory::Redefined.places({ "lib/box.rb" => BOX + RUNS + text }.merge(more)) }

  def test_what_a_user_passes_replaces_no_method_for_the_types_from_bodies_alone
    assert_empty places("")
    assert_includes Sigfactory::Redefined.places({ "lib/box.rb" => BOX + RUNS }).keys, ["lib/box.rb", 2]
  end

  def test_a_block_of_the_texts_counts_on_any_object
    ["Desk.on(one) { def x = 2 }", "Desk.step { def x = 2 }", "module Desk\n  step { def x = 2 }\nend", "BODY = -> { def x = 2 }", "BODY = proc { def x = 2 }", "Desk.open(kind) { attr_reader :x }",
     "Desk.open(kind) { alias x y }", "Desk.on(one) { define_singleton_method(:x) { 2 } }", "module Desk\n  def self.each(one, &block) = one.instance_exec(&block)\nend\nDesk.each(one) { def x = 2 }"].each do |line|
      assert_includes places("#{line}\n").keys, ["lib/box.rb", 2], line
    end
    assert_includes places("", "test/box_test.rb" => "Desk.on(one) { def x = 2 }\n").keys, ["lib/box.rb", 2], "in a test"
    ["Desk.on(one) { x }", "Desk.on(one) { def y = 2 }"].each { assert_empty places("#{_1}\n"), _1 }
  end

  # OtherBodies reads what a module of the texts holds
  # (test/probes/handed-blocks), and no text shows what one of a library does.
  def test_a_module_of_a_library_counts_for_any_name
    assert_includes places("Desk.mix(one, Comparable)\n").keys, ["lib/box.rb", 2]
    assert_empty places("module Late\n  def y = 2\nend\nDesk.mix(one, Late)\n")
  end

  # The checker alone runs the Steepfile, unless a text of the project does.
  def test_the_steepfile_hands_nothing_on
    steepfile = { "Steepfile" => "D = Steep::Diagnostic\ntarget(:lib) { configure_code_diagnostics(D::Ruby) }\n" }
    assert_empty places("", steepfile)
    assert_includes places("load \"Steepfile\"\n", steepfile).keys, ["lib/box.rb", 2]
  end

  def test_a_module_that_no_text_opens_is_a_library_s
    ["mix(one, Comparable)", "mix(one, Late::Names)", "LIST = [Kernel]", "names = Late\nmix(names)", "NAMES = Late\nmix(NAMES)", "@names = Late", "mix(with: Late)"].each { assert library?(_1), _1 }
    ["mix(one, String)", "one.is_a?(Comparable)", "mix(one, MAX_SIZE)", "names = Late\nnames::Order.new", "NAMES = Late\nNAMES.call", "class Order\n  include Comparable\nend", "module Late\nend\nmix(Late)", "Late = Module.new\nmix(Late)",
     "mix(one, Late.new)"].each { refute library?(_1), _1 }
  end

  def test_the_values_of_a_member
    made = "Hook = Data.define(:name, :block)\n"
    assert_equal %w[a b], values("#{made}Hook.new(name: 1, block: a)\nHook.new(1, b)\nOther.new(block: c)")
    assert_equal %w[a c], values("#{made}one = Hook.new(1, a)\none.with(block: c)")
    assert_equal %w[a], values("#{made}class Late < Hook\n  def self.of = new(1, a)\nend\nclass Other\n  def self.of = new(1, b)\nend")
    assert_equal [], values(made)
    ["Hook.new(*list)", "Hook.new(**list)", "Hook.new(name => 1)", "make(Hook)", "Hook.then { _1.new(1, a) }", "Object.const_get(\"Hook\")", "class Hook\n  def initialize(**) = super\nend", "Late = Struct.new(:block)"].each { assert_nil values("#{made}#{_1}"), _1 }
    assert_nil values("Hook = Struct.new(:name, :block)"), "a Struct can be written by a key"
  end

  private

  def library?(text) = Sigfactory::LibraryModules.handed?([Prism.parse(text).value])

  def values(text)
    tree = Prism.parse(text).value
    nodes = Sigfactory::Trees.nodes(tree)
    calls = nodes.grep(Prism::CallNode).group_by(&:name).transform_values { |each| each.map { [_1, tree] } }
    spelled = nodes.grep(Prism::StringNode).to_set(&:unescaped)
    Sigfactory::DataMembers.new([tree], calls:, initializers: nodes.grep(Prism::DefNode).select { _1.name == :initialize }, spelled:).values("block")&.map { |value, _| value.slice }
  end
end
