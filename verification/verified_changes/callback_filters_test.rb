# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_filters"

class CallbackFiltersTest < Minitest::Test
  Probe = VerifiedChanges::CallbackFilters

  def hooks(extra)
    source = <<~RUBY
      class Parent < ActionController::Base
        before_action :load, only: [:show, :edit]
      end
      class Child < Parent
        #{extra}
      end
    RUBY
    index = Prism.parse(source).value.statements.body.group_by { _1.constant_path.slice }
    Probe.chain(index, "Child")
  end

  def test_inheritance_and_filters
    rows = hooks("skip_before_action :load, only: :edit; prepend_before_action :reset, except: :index")
    assert_equal %w[reset load], rows.map(&:first)
    effects = { "load" => :set, "reset" => :clear }
    assert_equal :initialized, Probe.check(rows, :show, effects)
    assert_equal :unproven, Probe.check(rows, :edit, effects)
    assert_equal :unproven, Probe.check(rows, :index, effects)
  end

  def test_unknowns
    ["include Other", "before_action :load", "skip_before_action :unknown",
     "before_action :x, if: :flag", "before_action :x, only: variable",
     "before_action :x if enabled", "around_action :wrap"].each do |extra|
      assert_raises(Probe::Unknown) { hooks(extra) }
    end
    assert_raises(Probe::Unknown) { Probe.check(hooks(""), :show, {}) }
  end
end
