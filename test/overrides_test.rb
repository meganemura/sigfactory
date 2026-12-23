# frozen_string_literal: true

require "test_helper"

# Overrides says where a method of a class above may be answered by a body
# that no namespace lists. The probes of test/probes/unlisted-overrides run
# the same texts.
class OverridesTest < Minitest::Test
  BASE = "class Box\n  def title = \"t\"\nend\nclass Crate < Box\nend\n"

  def overrides(code, settled: Set.new)
    texts = { "lib/box.rb" => BASE, "lib/late.rb" => code }
    Sigfactory::Overrides.new(texts, texts.each_value.flat_map { Sigfactory::Outline.of(_1) }, settled)
  end

  # Box lists the method, and Crate stands below it.
  def place(code, name: "title", singleton: false)
    overrides(code).place(name, singleton, ->(owner) { owner == "Box" }, ->(owner) { owner == "Crate" })
  end

  def test_a_body_that_no_class_statement_shows_has_a_place
    ["Crate.class_eval do\n  def title = 1\nend", "Crate.class_exec { attr_reader :title }", "Crate.define_method(:title) { 1 }", "class Crate\n  def go\n    def title = 1\n  end\nend"].each do |code|
      assert_match(/ at lib\/late\.rb:\d\z/, place(code), code)
    end
    assert_equal "def at lib/late.rb:1", place("def Crate.title = 1", singleton: true)
    ["class Late\n  def title = 1\nend", "Crate.class_eval do\n  def size = 1\nend", "Crate.class_eval do\n  def self.title = 1\nend", "D = Class.new do\n  def title = 1\nend"].each { assert_nil place(_1), _1 }
  end

  def test_a_class_is_loose_where_no_text_settles_its_superclass
    ["class Late < pick\nend", "Parent = Box\nclass Late < Parent\nend", "Late = Class.new(Box)\nclass Late\nend", "Object.const_set(:Parent, Box)\nclass Late < Parent\nend",
     "Object.const_set(name, Box)\nclass Late < Parent\nend", "class Late < (big ? Box : Object)\nend",
     "class Late < [Box][0]\nend", "class Late < {key: Box}[:key]\nend", "class Late < Crate[1]\nend", "class Late < Struct.new(:a).then { Box }\nend"].each { assert_equal Set["Late"], overrides(_1).loose, _1 }
    ["class Late\nend", "class Late < Box\nend", "class Late < Struct.new(:a)\nend", "class Late < Data.define(:a)\nend", "class Late < Gem::Command\nend", "class Late < Gem::Migration[8.1]\nend", "Parent = 1\nclass Late < Struct\nend"].each { assert_empty overrides(_1).loose, _1 }
    assert_empty overrides("class Late < pick\nend", settled: Set["Late"]).loose, "the booted app gave the superclass"
  end

  def test_a_class_is_loose_where_it_mixes_in_what_no_constant_settles
    ["class Late\n  include Module.new { def title = 1 }\nend", "module Late\n  extend fields(:id)\nend", "class Late\n  prepend(*MODS)\nend", "Fields = Loud\nclass Late\n  include Fields\nend"].each { assert_equal Set["Late"], overrides(_1).loose, _1 }
    ["class Late\n  include Comparable\nend", "module Late\n  extend self\nend", "Other = Loud\nclass Late\n  include Loud\nend", "class Late\n  def go(box) = box.include(1)\nend"].each { assert_empty overrides(_1).loose, _1 }
    assert_empty overrides("class Late\n  include Module.new\nend", settled: Set["Late"]).loose, "the booted app gave the ancestors"
  end

  # What no outline holds, so that the families read it from here.
  def test_what_a_text_mixes_in_out_of_the_outlines_sight
    mixins = ->(code, settled: Set[]) { overrides(code, settled: settled).mixins.map { [_1.host, _1.mixed, _1.how, _1.direct] } }
    assert_equal [["Late", "Loud", :prepend, true]], mixins.("class Late\n  prepend Loud\nend")
    ["class Late\n  prepend Loud if big\nend", "module Late\n  self.prepend(Loud)\nend", "class Late\nend\nLate.prepend(Loud)"].each { assert_equal [["Late", "Loud", :prepend, false]], mixins.(_1), _1 }
    ["class Late\n  include Loud if big\nend", "class Late\n  begin\n    include Loud\n  end\nend", "class Late\n  big && include(Loud)\nend", "class Late\n  x = include(Loud)\nend"].each { assert_equal [["Late", "Loud", :include, false]], mixins.(_1), _1 }
    assert_equal [["Late", "Loud", :extend, false]], mixins.("class Late\n  extend Loud if big\nend")
    assert_empty mixins.("class Late\n  include Loud\nend"), "the outline holds it"
    assert_empty mixins.("class Late\n  prepend Loud\nend", settled: Set["Late"]), "the booted app gave the ancestors"
    assert_equal Set["Late"], overrides("Parent = Loud\nclass Late\n  prepend Parent\nend").loose
  end

  # A value may be any class or object, so the module counts for every one.
  def test_the_modules_that_a_text_mixes_into_a_value
    spread = ->(code) { overrides(code).spread.keys }
    ["class Late\n  def self.inherited(low) = low.include(Loud)\nend", "class Late\n  send(:include, Loud)\nend", "Class.new(Late) { include Loud }", "Class.new(Late).prepend(Shop::Loud)",
     "def go(late) = late.singleton_class.include(Loud)", "Late.instance_eval { extend Loud }", "module Loud\n  def self.included(base) = base.extend(self)\nend"].each { assert_equal ["Loud"], spread.(_1), _1 }
    assert_equal [nil], spread.("def go(late, loud) = late.extend(loud)")
    ["class Late\n  include Loud\nend", "class Late\n  include Loud if big\nend", "Late.include(Loud)"].each { assert_empty spread.(_1), _1 }
  end

  # Ruby's own methods behind include and extend, and code in a string.
  def test_other_ways_to_mix_a_module_into_a_value
    ["def go(late) = Loud.extend_object(late)", "module Loud\n  def self.on(late) = append_features(late)\nend", "Late.class_eval(\"include Loud\")", "def go(late) = Loud.send(:prepend_features, late)"].each { assert_includes overrides(_1).spread.keys, "Loud", _1 }
    assert_equal [nil], overrides("Late.class_eval(\"include \#{name}\")").spread.keys
    assert_empty overrides("Late.class_eval(\"attr_reader :size\")").spread
    assert_equal Set["Loud"], overrides("def go(late) = late.singleton_class.prepend(Loud)").spread_first
    assert_empty overrides("def go(late) = late.extend(Loud)").spread_first
  end

  def test_a_class_that_is_given_a_module_no_constant_names
    ["class Late\nend\n[Loud].each { |mod| Late.include(mod) }", "class Late\nend\nLate.include(*[Loud])"].each { assert_equal Set["Late"], overrides(_1).loose, _1 }
    assert_empty overrides("class Late\nend\nLate.include(Loud)").loose
  end

  # A class that a block opens stands in no outline either.
  def test_a_class_that_a_block_opens_is_an_unread_one
    space = overrides("[1].each do\n  class Late < Box\n    include Loud\n    def title = 1\n    def self.size = 1\n  end\nend").unread.fetch(0)
    assert_equal ["Late", ["Box"], ["Loud"], Set[["title", false], ["size", true]]], [space.name, space.parents, space.mixins, space.defined]
    assert_empty overrides("class Late < Box\nend").unread
  end

  # A body that no namespace lists, on a class whose methods the object runs.
  def test_an_unlisted_body_has_a_place_where_the_object_may_run_it
    place = lambda do |code, listed: false, ran: false, owners: Set[["Crate", false]]|
      overrides(code).unlisted("title", owners, ->(_, _) { listed }, ->(_) { ran })
    end
    ["Crate.class_eval { def title = 1 }", "class Crate\n  attr_reader(*NAMES)\nend", "class Crate\n  define_method(NAME) { 1 }\nend"].each do |code|
      assert_match(/ at lib\/late\.rb:\d\z/, place.(code), code)
      assert_nil place.(code, owners: Set[["Crate", true]]), code
      assert_nil place.(code, listed: true), code
    end
    # What the boot ran under a name that no text gives, the facts list.
    assert_nil place.("class Crate\n  attr_reader(*NAMES)\nend", ran: true)
    refute_nil place.("Crate.class_eval { def title = 1 }", ran: true)
    assert_equal "a member of Struct.new(*NAMES), the superclass of Row,", place.("class Row < Struct.new(*NAMES)\nend", owners: Set[["Row", false]])
    assert_equal "a member of the class made at lib/late.rb:1", place.("Row = Struct.new(*NAMES)", owners: Set[["Row", false]])
    assert_nil place.("Row = Struct.new(:id)", owners: Set[["Row", false]])
  end

  # What may stand above a class whose ancestry no text settles.
  def test_any_body_of_the_name_may_stand_above_a_loose_class
    assert_equal "def at lib/late.rb:2", overrides("class Late\n  def size = 1\nend").anywhere("size")
    assert_equal "attr_reader at lib/late.rb:2", overrides("class Late\n  attr_reader(*NAMES)\nend").anywhere("size")
    assert_nil overrides("class Late\n  def length = 1\nend").anywhere("size")
  end

  # A file that the boot does not load, and that no outline holds.
  def test_an_unread_text_shows_its_classes_and_their_writes
    late = "class Late < Box\n  include Loud\n  def title = @mine = 1\nend\nBox.class_eval { def go = @any = 1 }\n@top = 1\ntask(:go) { @rake = 1 }\n"
    texts = { "lib/box.rb" => BASE, "app/loud.rb" => "module Loud\n  include Deep\nend\nmodule Deep\n  def set = @deep = 1\nend\n", "tmp/late.rb" => late }
    found = Sigfactory::Overrides.new(texts, texts.values.take(2).flat_map { Sigfactory::Outline.of(_1) }, Set.new, unread: texts.slice("tmp/late.rb"))
    space = found.unread.fetch(0)
    assert_equal ["Late", ["Box"], ["Loud"], Set[["title", false]]], [space.name, space.parents, space.mixins, space.defined]
    assert_equal({ ["Late", "@mine"] => "tmp/late.rb:3", ["Late", "@deep"] => "app/loud.rb:5" }, found.written_on)
    assert_equal({ "@any" => "tmp/late.rb:5" }, found.written_anywhere)
    assert_equal "Late#title in tmp/late.rb", found.place("title", false, ->(_) { true }, ->(owner) { owner == "Late" })
    assert_empty found.loose
    ["class Late < Box\n  include pick\nend", "Alias = Loud\nclass Late < Box\n  include Alias\nend"].each do |code|
      assert_equal Set["Late"], Sigfactory::Overrides.new(texts.merge("tmp/late.rb" => code), [], Set.new, unread: { "tmp/late.rb" => code }).loose, code
    end
    assert_nil found.place("title", true, ->(_) { true }, ->(owner) { owner == "Late" })
  end

  # A member that a call names stands on the class it makes, ahead of a
  # module that the class mixes in.
  def test_a_member_of_a_made_class_has_a_place
    member = ->(code, name: "title") { overrides(code).place(name, false, ->(_) { false }, ->(owner) { owner == "Tag" })&.delete_suffix(" of the class made at lib/late.rb:1") }
    ["Tag = Struct.new(:title) { include Lab }", "Tag = Struct.new(\"Tag\", :size, :title) { include Lab }", "Tag = Data.define(:title) { include Lab }", "Tag ||= Struct.new(:title)",
     "class Tag < Struct.new(:title) { include Lab }\nend", "Tag = maker(:title) { include Lab }", "Tag = Struct.new(*names)", "Struct.new(:title) { include Lab }", "Struct.new(:title).include(Lab)"].each do |code|
      assert_equal "the member title", member.(code), code
    end
    # The module answers ahead of a parent's member, and no text gives the
    # member of a class that nothing names a module.
    ["class Tag < Struct.new(:title)\n  include Lab\nend", "Tag = Struct.new(:size) { include Lab }", "Tag = Class.new(Box) { include Lab }", "Other = Struct.new(:title)", "Tag = Data.define"].each { assert_nil member.(_1), _1 }
    assert_nil overrides("Tag = Struct.new(:title)").place("title", true, ->(_) { false }, ->(_) { true })
  end

  # A method taken as an object may run on an object without its module.
  def test_a_method_taken_as_an_object_has_a_place
    ["Lab.instance_method(:title).bind_call(box)", "Lab.public_instance_method('title')"].each do |code|
      assert_equal ["lib/late.rb:1", nil], %w[title size].map { |name| overrides(code).taken(name) }, code
    end
    ["Lab.instance_method(name)", "box.method(:size).unbind", "Lab.send(:instance_method, name)", "take(:unbind)"].each { assert_equal "lib/late.rb:1", overrides(_1).taken("title"), _1 }
    ["box.method(:title).call", "# instance_method", "\"\\xFF\\xD8\"; include Lab"].each { assert_nil overrides(_1).taken("title"), _1 }
  end

  # A block may run on any class that its call is given or makes.
  def test_a_def_in_a_block_of_an_unknown_call_may_define_on_any_class
    owners = ->(code) { Sigfactory::Redefined.definitions({ "lib/late.rb" => code }).find { _1.names == ["title"] }.owners }
    ["maker(Box) { def title = 1 }", "K.new(Box) { def title = 1 }", "Class.new(pick) { def title = 1 }"].each { assert_nil owners.(_1), _1 }
    assert_equal ["Box"], owners.("Class.new(Box) { def title = 1 }")
    ["Struct.new(:a) { def title = 1 }", "Class.new { def title = 1 }"].each { assert_equal [Sigfactory::Redefined::MADE], owners.(_1), _1 }
    ["[1].each { def title = 1 }", "describe('it') { def title = 1 }"].each { assert_equal ["Object"], owners.(_1), _1 }
    assert_equal ["Late"], owners.("class Late\n  scope :old, -> { all }, if: [:a] do\n    def title = 1\n  end\nend"), "a macro's own class"
    assert_nil owners.("class Late\n  scope :old, Box do\n    def title = 1\n  end\nend")
    assert_equal ["Late"], owners.("maker(Box) do\n  class Late\n    def title = 1\n  end\nend"), "a class statement is not changed by the block around it"
  end
end
