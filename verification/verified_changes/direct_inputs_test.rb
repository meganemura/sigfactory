# frozen_string_literal: true

require "minitest/autorun"
require_relative "input_probe"
require_relative "direct_inputs"

class DirectInputsTest < Minitest::Test
  Inputs = VerifiedChanges::DirectInputs

  def consume(text)
    @result = text
  end

  def normalize
    self.consume(["a", "b"].join)
    self.consume(" x ".strip)
    self.consume("x".gsub(/x/, "b"))
  end

  def test_replay_without_application_proof
    call = method(:normalize)
    _, edges = InputProbe.capture(call) { call.call }
    assert_equal %w[Array#join String#strip String#gsub], edges.map { _1[:producer] }
    assert_equal 3, Inputs.replay(__FILE__, edges)
    assert_raises(RuntimeError) { Inputs.replay(__FILE__, [edges.first.merge(argument: 1)]) }
  end

  def test_position_and_unsupported_shapes
    Dir.mktmpdir do |dir|
      file = File.join(dir, "example.rb")
      File.write(file, <<~CODE)
        def render(parts)
          deliver(42, parts.join, "abc".strip)
          deliver(File.join("dir", "file"))
          deliver(Rails.root.join("dir"))
          deliver(parts&.join)
          deliver(*parts, parts.join)
          deliver(parts.join.dup)
          deliver("x".gsub(/x/))
          deliver(label: parts.join)
        end
      CODE
      rows = Inputs.scan(file)
      assert_equal [1, 2], rows.map { _1[:position] }
      Inputs.verify(rows)
      assert_raises(RuntimeError) { Inputs.verify([rows.first.merge(position: 0)]) }
    end
  end
end
