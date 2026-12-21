# frozen_string_literal: true

require "minitest/autorun"
require_relative "truthiness"

class NegationTest < Minitest::Test
  def test_ruby_lookup_and_override
    klass = Class.new
    object = klass.new
    core = BasicObject.instance_method(:!)
    assert_equal BasicObject, object.method(:!).owner
    refute !object
    assert !nil
    assert !false
    refute !0
    refute !""
    # This fixture controls the definitions. Owner names alone cannot
    # certify that a running application's core implementation is intact.
    chain = lambda do
      klass.ancestors.map do |owner|
        next ".miss" unless owner.instance_methods(false).include?(:!)
        owner.instance_method(:!) == core ? ".body 0" : ".body 1"
      end
    end
    old = chain.call
    klass.define_method(:!) { :unexpected }
    assert_equal :unexpected, !object
    current = chain.call
    index = old.index(".body 0")
    models = VerifiedChanges::MethodInputs::MODELS + ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness", "Negation"]
    Constructor.verify(<<~LEAN, models: models)
      import Negation
      open Lookup Negation
      def before : List Slot := [#{old.join(', ')}]
      def after : List Slot := [#{current.join(', ')}]
      theorem original : accepts before #{index} 0 = true := by decide
      example : accepts after #{index} 0 = false := by decide
      example : invoke after (.other 3) (.other 4) = some (.other 4) := by decide
    LEAN
  end
end
