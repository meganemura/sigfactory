# frozen_string_literal: true

require "test_helper"

# Which lines of the app may give a controller another chain of callbacks than
# the one the booted app showed.
class UnsureCallbacksTest < Minitest::Test
  def test_a_line_that_every_boot_runs_leaves_nothing_open
    ["before_action :a, if: :b", "%i[a b].each { before_action _1 }", "before_action(:a) { copy }", "with_options(only: :show) { before_action :a }",
     "included do\n    before_action :a\n  end", "def self.included(base)\n    base.before_action :a\n  end", "after_action :a if Z", "layout :a",
     "class_methods do\n    def allow = skip_before_action(:a)\n  end\n  allow", "def self.allow(*names) = before_action(*names)\n  allow :a", "include Low"].each do |line|
      found = read(line)
      assert_equal [[], nil], [found.names.to_a, found.any], line
    end
  end

  def test_a_line_that_some_boots_leave_out_gives_its_names
    ["before_action(:a) if Rails.env.production?", "skip_before_action :a unless Z", "Z && prepend_before_action(:a)", "Z ? before_action(:a) : nil",
     "case Z\n  when 1 then before_action(:a)\n  end", "included do\n    next if Z\n\n    before_action :a\n  end", "begin\n    before_action :a\n  rescue NameError\n    nil\n  end",
     "def go = self.class.before_action(:a)", "def self.go = Other.before_action(:a)", "def go = Other.send(:before_action, :a)", "Other.set_callback(:process_action, :before, :a)",
     "Later.new { before_action :a }", "before_action(-> { a }) if Z", "before_action(if: :a) { nil } if Z"].each do |line|
      found = read(line)
      assert_equal [["a"], nil], [found.names.to_a, found.any], line
    end
  end

  def test_names_that_the_text_does_not_give
    ["before_action(*NAMES) if Z", "before_action(name) if Z", "before_action(&run) if Z", "def go = Other.public_send(:before_action)"].each do |line|
      assert_equal "app/controllers/lows_controller.rb:2", read(line).any, line
    end
  end

  def test_what_the_app_brings_a_controller_by_a_macro_or_a_module
    macros = { "app/controllers/concerns/loads.rb" => "module Loads\n  def self.included(base) = base.before_action(:first)\n\n  class_methods do\n    def loads(name) = prepend_before_action(name, :always)\n  end\nend\n" }
    assert_empty read("include Loads\n  loads :a", macros).names
    assert_equal Set["a", "always", "loads"], read("loads(:a) if Z", macros).names
    assert_equal Set["a", "always", "loads"], read("def go = Other.loads(:a)", macros).names
    assert_equal Set["first", "always"], read("include Loads if Z", macros).names
    assert_equal Set["first", "always"], read("def go = Other.include(Loads)", macros).names
  end

  def test_a_macro_that_an_object_of_the_module_would_have_is_read_where_it_is_called
    file = ->(text) { { "app/controllers/concerns/loads.rb" => "module Loads\n#{text}end\n" } }
    handed = file.("  def loads(name) = prepend_before_action(name)\n  def loads_two(*names) = loads(*names)\n")
    found = read("extend Loads\n  loads :a\n  loads_two :a, :b", handed)
    assert_equal [[], nil], [found.names.to_a, found.any]
    assert_equal [["a", "loads"], nil], read("loads(:a) if Z", handed).then { [_1.names.sort, _1.any] }
    assert_equal [["a", "loads", "loads_two"], nil], read("loads_two(:a) if Z", handed).then { [_1.names.sort, _1.any] }
    assert_equal [["a"], nil], read("def go = Other.send(:loads_two, :a)", handed).then { [_1.names.to_a - %w[send loads loads_two], _1.any] }
    assert_equal "app/controllers/lows_controller.rb:2", read("loads_two(name) if Z", handed).any

    # A name that the macro makes itself is known at no call that may not run.
    ["  def loads(name) = before_action(\"load_\#{name}\")\n", "  def loads(name)\n    name = \"load_\#{name}\"\n    before_action name\n  end\n",
     "  def loads(name, found = \"load_\#{name}\") = before_action(found)\n", "  def made(name) = before_action(\"load_\#{name}\")\n  def loads(name) = made(name)\n"].each do |text|
      assert_nil read("extend Loads\n  loads :a", file.(text)).any, text
      assert_equal "app/controllers/lows_controller.rb:2", read("loads(:a) if Z", file.(text)).any, text
    end
  end

  def test_a_file_of_the_configuration_runs_at_each_boot_and_a_test_in_none
    line = "[One, Two].each { |one| one.before_action :a }\n"
    assert_empty Sigfactory::UnsureCallbacks.read({ "config/initializers/a.rb" => line }).names
    assert_equal Set["a"], Sigfactory::UnsureCallbacks.read({ "config/initializers/a.rb" => "One.before_action(:a) if Z\n" }).names
    assert_equal Set["a"], Sigfactory::UnsureCallbacks.read({ "lib/a.rb" => line }).names
    assert_empty Sigfactory::UnsureCallbacks.read({ "spec/a_spec.rb" => line }).names
  end

  def test_the_facts_say_that_such_a_callback_may_not_run_and_may_run_first
    callback = ->(name) { Sigfactory::Facts::ActionCallback.new(method: name, only: nil, except: [], conditional: false) }
    controller = Sigfactory::Facts::Controller.new(name: "::LowsController", actions: ["show"], callbacks: [callback.("load"), callback.("a")], defined: {})
    facts = Struct.new(:controllers) { def with(controllers:) = self.class.new(controllers) }.new([controller])
    told = ->(line) { Sigfactory::UnsureCallbacks.apply(facts, { "app/controllers/lows_controller.rb" => text(line) }).controllers.first }
    assert_equal controller, told.("before_action :a")
    found = told.("skip_before_action(:load) if Z")
    assert_equal [["load", true], ["a", false]], found.callbacks.map { [_1.method, _1.conditional] }
    assert_equal ["load"], found.arounds.map(&:method)
  end

  private

  def text(line) = "class LowsController < ApplicationController\n  #{line}\nend\n"

  def read(line, more = {}) = Sigfactory::UnsureCallbacks.read({ "app/controllers/lows_controller.rb" => text(line), **more })
end
