# frozen_string_literal: true

require "minitest/autorun"
require_relative "reader_observations"

class ConstantObservationTest < Minitest::Test
  def candidate(body, frozen: true)
    tree = Prism.parse(<<~CODE).value
      # frozen_string_literal: #{frozen}
      class Example
        #{body}
        def paid? = status == TARGET
      end
    CODE
    method = tree.statements.body.first.body.body.last
    rhs = method.body.body.last.arguments.arguments.first
    VerifiedChanges::ReaderObservations.constant_candidate({ tree: tree, method: method }, rhs)
  end

  def test_static_candidates
    assert_equal "ok", candidate('TARGET = "ok"').unescaped
    refute candidate('TARGET = "ok"', frozen: false)
    refute candidate('TARGET = "ok"; TARGET = "other"')
    refute candidate('TARGET = "ok" if condition')
    refute candidate('TARGET = dynamic')
  end

  class Parent
    TARGET = "paid"
  end

  class Child < Parent
    def matches?(status) = status == TARGET
  end

  def test_binding_and_contents_are_independent
    child = Child.new
    assert child.matches?("paid")
    code = +"import ConstantObservation\nopen ConstantObservation\n"
    replay = lambda do |generation, expected|
      direct = Child.const_defined?(:TARGET, false)
      owner = direct ? Child : Parent
      text = owner.const_get(:TARGET, false)
      node = Prism.parse(text.inspect).value.statements.body.first
      term = VerifiedChanges::ReaderObservations.literal_term(:text_equality, node)
      slot = direct ? "some (.body #{generation})" : "some .miss"
      code << "example : acceptsTarget #{generation} \"paid\" ⟨[#{slot}, some (.body 1)], #{term}⟩ = #{expected} := by decide\n"
    end
    replay.call(1, true)
    # The fixture assigns a new ID on every binding event, even when
    # Ruby reuses the very same frozen String.
    Child.const_set(:TARGET, Parent::TARGET)
    assert child.matches?("paid")
    assert_same Parent::TARGET, Child.const_get(:TARGET, false)
    replay.call(2, true)
    code << 'example : acceptsTarget 1 "paid" ⟨[some (.body 2), some (.body 1)], "paid"⟩ = false := by decide' << "\n"
    Child.send(:remove_const, :TARGET)
    Child.const_set(:TARGET, +"paid")
    before = Child::TARGET
    before.replace("sent")
    assert_same before, Child::TARGET
    refute child.matches?("paid")
    assert child.matches?("sent")
    replay.call(3, false)
    models = VerifiedChanges::ReaderContracts::MODELS + %w[LiteralObservation ConstantObservation]
    Constructor.verify(code, models: models)
  ensure
    Child.send(:remove_const, :TARGET) if Child.const_defined?(:TARGET, false)
  end
end
