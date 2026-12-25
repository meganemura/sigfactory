# frozen_string_literal: true

require "test_helper"

# The defs that no controller answers with, by where they stand.
class ForeignDefsTest < Minitest::Test
  HOSTS = Set["Base", "Object", "ApplicationController", "ItemsController"].freeze

  # The names of the defs in the text that count as another class's.
  def names(text, more = "", hosts: HOSTS)
    trees = { "a.rb" => text, "b.rb" => more }.transform_values { Sigfactory::Trees.of(_1).value }
    found = Sigfactory::ForeignDefs.places(trees, hosts)
    text.enum_for(:scan, /def (?:self\.)?(\w+)/).filter_map { $1.to_sym if found.include?(["a.rb", $~.begin(0)]) }
  end

  def test_the_defs_of_a_class_that_no_controller_descends_from
    assert_equal [:cache], names("class PageCache\n  def cache = 1\nend\n")
    assert_equal [:cache], names("on_load(:a) do\n  class Pages::PageCache\n    private def cache = 1\n  end\nend\n")
    assert_equal %i[cache keep], names("class PageCache\n  class << self\n    def cache = 1\n  end\n  def self.keep = 1\nend\n")
    assert_equal [:cache], names("class PageCache\n  module Quiet\n    def cache = super\n  end\n  prepend Quiet\nend\n")
  end

  def test_a_def_that_a_controller_may_answer_with
    [
      "def cache = 1", "module Quiet\n  def cache = 1\nend", "class Object\n  def cache = 1\nend", "class ItemsController\n  def cache = 1\nend", "class ActionController::Base\n  def cache = 1\nend",
      "class SheetsController\n  def cache = 1\nend", "class PageCache\n  included do\n    def cache = 1\n  end\nend", "class PageCache\n  class << Items\n    def cache = 1\n  end\nend",
      "class PageCache\n  def run(one)\n    def one.cache = 1\n  end\nend"
    ].each { |text| assert_empty names(text) - [:run], text }
    assert_empty names("class PageCache\n  def cache = 1\nend\n", hosts: nil)
    assert_empty names("class PageCache\n  def cache = 1\nend\n", "PageCache = Items")
  end

  def test_a_module_that_another_text_names
    text = "class PageCache\n  module Quiet\n    def cache = super\n  end\nend\n"
    assert_equal [:cache], names(text, "Loud")
    ["include PageCache::Quiet", "PageCache.const_get(:Quiet)", "\"PageCache::Quiet\".constantize", "Quiet = Loud"].each { |more| assert_empty names(text, more), more }
  end

  def test_a_module_that_the_class_hands_to_a_controller
    ["ActionController::Base.prepend(Quiet)", "on_load(:action_controller) { prepend Quiet }", "def self.install(on) = on.prepend(Quiet)", "prepend Quiet if on?", "KEPT = Quiet", "Quiet.prepended(self)"].each do |line|
      assert_empty names("class PageCache\n  module Quiet\n    def cache = super\n  end\n  #{line}\nend\n") - [:install], line
    end
    assert_empty names("class PageCache\n  def cache = 1\nend\n", "Object.const_set(:PageCache, Items)")
    assert_empty names("class PageCache\n  def cache = 1\nend\n", "Object.const_set(name, Items)")
  end

  # Rails hands the controller to its own classes, and a def that is patched
  # there may run what the controller defines by a name that no text shows.
  def test_a_class_that_may_run_a_method_that_its_text_does_not_name
    more = "class Cleaner\n  def self.clean(one) = one.wipe\nend\nWIPE = proc { _1.wipe }\n"
    ["one.send(name)", "one.each(&kept)", "one.instance_exec { @item = nil }", "one.instance_variable_set(:@item, nil)", "WIPE.call(one)", "one.process(name)", "Cleaner.clean(one)", "Cleaner.new(one).clean"].each do |body|
      assert_empty names("class PageCache\n  def cache(one) = (#{body}; super)\nend\n", more), body
    end
    assert_empty names("class PageCache\n  def cache = super\n  def clear(one) = one.send(name)\nend\n", more)
    ["one.size", "Cleaner.list", "one.map { |each| each.to_s }", "one.each(&:wipe)", "File.write(one, name)"].each do |body|
      assert_equal [:cache], names("class PageCache\n  def cache(one) = (#{body}; super)\nend\n", more), body
    end
  end

  def test_the_classes_above_every_controller

    above = { "ItemsController" => "ApplicationController", "ApplicationController" => "::ActionController::Base", "GuestsController" => "Library::Guests" }
    hosts = ->(*names) { Sigfactory::ForeignDefs.hosts(names) { |name| above[name] } }
    assert_equal Set["Base", "API", "Metal", "Object", "BasicObject", "ItemsController", "ApplicationController"], hosts.("::ItemsController")
    assert_nil hosts.("ItemsController", "GuestsController")
  end
end
