# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_includes"

class CallbackIncludesTest < Minitest::Test
  Probe = VerifiedChanges::CallbackIncludes
  SRC = <<~RUBY
    module A
      extend ActiveSupport::Concern
      included do
        before_action :load
      end
    end
    module B
      extend ActiveSupport::Concern
      included do
        before_action :reset
      end
    end
    module Plain
      def helper = nil
    end
    class Base < ActionController::Base
      include A, B
    end
    class Child < Base
      include Plain
      include B
    end
  RUBY

  def expand(src)
    tree = Prism.parse(src)
    assert tree.success?
    classes, mods = [Prism::ClassNode, Prism::ModuleNode].map do |type|
      tree.value.statements.body.grep(type).group_by { _1.constant_path.slice }
    end
    Probe.expand_chain(classes, mods, "Child", [])
  end

  def test_ancestor_order_and_repeated_concern
    hooks = expand(SRC)
    assert_equal %w[reset load], hooks.map(&:first)
    assert_equal :initialized, Probe.check(hooks, :show, "load" => :set, "reset" => :clear)
  end

  def test_unknowns
    ["include Missing", "include dynamic", "include A if enabled"].each do |line|
      assert_raises(Probe::Unknown) { expand(SRC.sub("include Plain", line)) }
    end
    ["def self.included(base) = nil", "X = build", "include A"].each do |line|
      assert_raises(Probe::Unknown) { expand(SRC.sub("def helper = nil", line)) }
    end
    assert_raises(Probe::Unknown) { expand(SRC.sub("before_action :load", "install_hooks")) }
  end
end
