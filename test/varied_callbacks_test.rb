# frozen_string_literal: true

require "test_helper"

# The forms whose text says that every process gives a controller the same
# callbacks, and the ones that count as a doubt.
class VariedCallbacksTest < Minitest::Test
  def places(body, more: "", head: "class ItemsController < ApplicationController", macros: Set[])
    trees = { "a.rb" => "#{head}\n#{body}\nend\n", "b.rb" => more }.transform_values { Sigfactory::Trees.parse(_1).value }
    Sigfactory::VariedCallbacks.places(trees, macros).map(&:owner)
  end

  OWNER = ["::ItemsController"].freeze
  GUARD = "before_action :require_item, except: OPEN"

  def test_a_list_that_a_text_changes_after_its_write
    ["", "OPEN.include?(:show)", "OPEN.size", "PUBLIC = [*OPEN, :new]", "skip_before_action :a, only: OPEN"].each { |line| assert_empty places("OPEN = %i[index]\n#{line}\n#{GUARD}"), line }
    ["OPEN << :show", "OPEN.push(:show)", "OPEN[0] = :show", "OPEN[0] ||= :show", "OTHER = OPEN", "OTHER = [OPEN]", "fill(OPEN)", "def self.open = OPEN", "OPEN.each { |one| one }", "const_get(:OPEN) << :show", "eval(\"OPEN << :show\")", "Object.const_get(name)"].each do |line|
      assert_equal OWNER, places("OPEN = %i[index]\n#{line}\n#{GUARD}"), line
      assert_equal OWNER, places("OPEN = %i[index]\n#{GUARD}", more: line), line
      assert_empty places("OPEN = %i[index].freeze\n#{GUARD}", more: line), line
    end
    assert_equal OWNER, places("OPEN = BASE\n#{GUARD}", more: "BASE = %i[index]\nBASE << :show")
  end

  def test_a_list_that_a_class_method_changes
    ask = ->(line) { places("def self.gate(*names, **rest, &block)\n  #{line}\n  before_action(*names, **rest, &block)\nend\ngate :require_item", macros: Set["gate"]) }
    ["", "names.include?(:a)"].each { |line| assert_empty ask.(line), line }
    ["names << :a if ENV[\"OPEN\"]", "rest[:only] = :a", "rest.delete(:only)", "fill(names)"].each { |line| assert_equal OWNER, ask.(line).uniq, line }
  end

  def test_a_module_that_an_expression_chooses
    ["include Gate", "include Gates::Shut", "extend self", "include Rails.application.routes.url_helpers", "include(Module.new { def a = 1 })", "KIND = Gate\ninclude KIND", "send(:include, Gate)"].each { |line| assert_empty places(line), line }
    ["include(ENV[\"OPEN\"] ? OpenGate : ShutGate)", "include Gates.pick", "KIND = ENV[\"OPEN\"] ? OpenGate : ShutGate\ninclude KIND", "send(:include, Gates.pick)", "include const_get(name)", "def self.gate(kind) = include(kind)"].each { |line| assert_equal OWNER, places(line), line }
    assert_equal ["::Gate"], places("def self.included(base) = base.include(Gates.pick)", head: "module Gate")
    assert_empty places("def self.included(base) = base.include(Other)", head: "module Gate")
    assert_empty places("def show = include(Gates.pick)")
  end

  def test_a_superclass_that_an_expression_chooses
    ask = ->(parent, more = "") { places("", head: "class ItemsController < #{parent}", more:) }
    ["Base", "Bases::Shut", "ActiveRecord::Migration[8.1]", "Struct.new(:a)", "Class.new(Base)"].each { |parent| assert_empty ask.(parent), parent }
    ["(ENV[\"OPEN\"] ? OpenBase : ShutBase)", "Bases.pick", "Bases[:shut]", "Class.new(Bases.pick)"].each { |parent| assert_equal OWNER, ask.(parent), parent }
    assert_equal OWNER, ask.("Base", "Base = ENV[\"OPEN\"] ? OpenBase : ShutBase")
    assert_empty ask.("Base", "Base = ShutBase")
    assert_equal ["::Items"], places("", head: "class Other", more: "Items = Class.new(ENV[\"OPEN\"] ? OpenBase : ShutBase)")
  end
end
