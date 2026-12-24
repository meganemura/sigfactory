# frozen_string_literal: true

require "test_helper"

# Which methods of a view may write one of its variables while it renders.
class ViewWritersTest < Minitest::Test
  DROP = "module ShownHelper\n  def drop_shown = @shown = nil\nend\n"

  def names(*texts, variable: "@shown", &on_view)
    Sigfactory::ViewWriters.new(texts.each_with_index.to_h { |text, at| ["app/#{at}.rb", text] }, &on_view || proc { true }).names(variable)
  end

  def test_a_helper_that_writes_it_and_the_ones_that_call_that
    more = "module OtherHelper\n  def twice\n    2.times { drop_shown }\n  end\n\n  def deeper = twice\n\n  def apart = 1\nend\n"

    assert_equal %w[drop_shown twice deeper], names(DROP, more)
    assert_equal [], names(DROP, more, variable: "@other")
    assert_equal %w[drop_shown], names("class ShownController\n  helper do\n    def drop_shown = @shown ||= 1\n  end\n\n  def show = @shown = 1\nend\n")
    assert_equal [], names("class ShownController\n  def show = @shown = 1\nend\n"), "a controller's write is on the controller"
  end

  def test_a_module_that_no_view_has_writes_elsewhere
    concern = "module Shop\n  module Guarded\n    included { before_action :load_shown }\n\n    def load_shown = @shown = 1\n\n    attr_writer :shown\n  end\nend\n"
    asked = [] #: Array[String]
    on_view = ->(one) { (asked << one) && one != "::Shop::Guarded" }

    assert_equal %w[drop_shown], names(DROP, concern, &on_view)
    assert_equal %w[::Shop::Guarded ::ShownHelper], asked.sort
    assert_nil names(DROP, concern)
    assert_equal %w[drop], names("class ShownController\n  helper Module.new { def drop = @shown = nil }\nend\n") { false }, "a module with no name"
  end

  def test_a_method_of_the_module_itself_is_none_of_the_view
    assert_equal %w[drop_shown], names(DROP, "module RunHelper\n  def self.run(name) = 1.public_send(name)\nend\n", "class Sheet\n  def show = RunHelper.run(:ago)\nend\n")
    assert_equal %w[drop_shown clear], names(DROP, "module RunHelper\n  def self.included(base)\n    base.class_eval { def clear = drop_shown }\n  end\nend\n")
    assert_nil names(DROP, "module RunHelper\n  def self.run(view) = view.drop_shown\nend\n")
  end

  def test_a_method_that_computes_a_name_may_run_it
    assert_equal %w[drop_shown run], names(DROP, "module RunHelper\n  def run(name) = public_send(name)\n\n  def known = public_send(:known_one)\nend\n")
    assert_equal [], names("module RunHelper\n  def run(name) = public_send(name)\nend\n")
  end

  UNNAMED = {
    "an alias" => "module AliasHelper\n  alias clear_shown drop_shown\nend\n",
    "a symbol" => "class Later\n  RUNS = %i[drop_shown].freeze\nend\n",
    "an object that holds the view" => "class Dropper\n  def initialize(view) = @view = view\n\n  def call = @view.drop_shown\nend\n",
    "an object that passes its calls on" => "class Shown < SimpleDelegator\n  def call = drop_shown\nend\n",
    "a writer" => "module WriterHelper\n  attr_writer :shown\nend\n",
    "a write in no def" => "module MadeHelper\n  define_method(:clear) { @shown = nil }\nend\n"
  }.freeze

  UNNAMED.each do |shape, text|
    define_method("test_#{shape.tr(" ", "_")}_leaves_no_name_to_look_for") { assert_nil names(DROP, text) }
  end

  def test_what_a_template_may_run
    run = ->(code) { Sigfactory::ViewWriters.run_by?(code, %w[drop_shown]) }

    assert run.("card do\n  drop_shown\nend\n")
    assert run.("public_send(name)\n")
    assert run.("[self].each(&name.to_proc)\n")
    refute run.("public_send(:other)\n'send drop shown'\ntry(:other)\n")
    refute run.("drop_shown_later\n")
    refute Sigfactory::ViewWriters.run_by?("public_send(name)", [])
  end
end
