# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_constructor"

class MemoPrefixTest < Minitest::Test
  def test_proofs
    models = VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness",
       "MemoResult", "MemoConstructor", "MemoWrites", "MemoOptional", "MemoPrefix"]
    Constructor.verify("import MemoPrefix\n#check MemoPrefix.preserved\n#check MemoPrefix.normal\n", models: models)
  end

  class Box
    def run(old, write, log, fail_at, delayed)
      @item = old
      events = []
      prefix = lambda do
        events << :read if log
        @item = write unless write == :keep
        raise "prefix" if fail_at == :prefix
        :input
      end
      build = lambda do |input|
        events << input
        raise "build" if fail_at == :build
        :fresh
      end
      result = if delayed
        @item ||= build.call(prefix.call)
      else
        input = prefix.call
        @item ||= build.call(input)
      end
      [events, @item, result]
    rescue RuntimeError => e
      [events, @item, e.message]
    end
  end

  def test_silent_rebuild_can_restore_identity
    original = Object.new
    clear = -> { @item = nil }
    @item = original
    clear.call
    eager = @item ||= original
    assert_same original, @item
    @item = original
    delayed = @item ||= (clear.call; original)
    assert_same eager, delayed
    assert_same original, @item
  end

  def test_observable_changes
    [nil, false, :cached, 0, ""].product([:keep, nil, false, :other, :cached],
                                        [true, false], [nil, :prefix, :build]).each do |args|
      old, write, log, fail_at = args
      post = write == :keep ? old : write
      # The fixture always observes the constructor invocation.
      same = old ? (!log && post == old && fail_at != :prefix) : (fail_at == :prefix || !post)
      assert_equal same, Box.new.run(*args, false) == Box.new.run(*args, true), args.inspect
    end
  end
end
