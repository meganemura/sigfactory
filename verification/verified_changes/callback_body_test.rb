# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_body"

class CallbackBodyTest < Minitest::Test
  Probe = VerifiedChanges::CallbackBody
  class Sample
    def writes
      @x = nil
      @x = Object.new
      @y = nil
    end

    def branch
      @x = Object.new if ready
    end

    def other
      @x = String.new
    end

    def mixed
      log
      @x = nil
    end

    def dynamic
      @x = target.new
    end
  end

  def test_sequence
    assert_equal [[:@x, false], [:@x, true], [:@y, false]], Probe.writes(Sample.instance_method(:writes), :Object)
  end

  def test_unsupported
    %i[branch other mixed dynamic].each do |name|
      assert_raises(Probe::Unknown) { Probe.writes(Sample.instance_method(name), :Object) }
    end
  end
end
