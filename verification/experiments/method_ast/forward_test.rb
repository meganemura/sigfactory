# frozen_string_literal: true

require "minitest/autorun"
require "fileutils"
require "tmpdir"
require "open3"
require_relative "forward"

class ForwardTest < Minitest::Test
  def fixture(action, count, mix = "")
    params = %w[a b c].take(count).join(", ")
    <<~RUBY
      module Swap
        def label(x, y) = super(y, x)
      end
      class Parent
        def label(#{params}) = [#{params}]
      end
      class Child < Parent
        #{mix}
        def label(x, y) = #{action}
      end
    RUBY
  end

  # Only the fixed synthetic test templates enter the Ruby oracle.
  def oracle(source, args)
    scope = Module.new
    scope.module_eval(source)
    [:returned, scope.const_get(:Child, false).new.label(*args)]
  rescue ArgumentError => e
    match = e.message.match(/given (\d+), expected (\d+)/)
    raise unless match
    [:arity_error, match[2].to_i, match[1].to_i]
  end

  def slots(model)
    frames = model.frames.each
    values = model.lookup.prefix.map do |slot|
      next ".#{slot.kind}" unless slot.definition
      frame = frames.next
      @registry[slot] ||= [@registry.size, frame]
      ".body #{@registry.fetch(slot).first}"
    end
    "[#{values.join(', ')}]"
  end

  def test_replay
    @registry = {}
    examples = []
    prior = nil
    actions = ["super", "super()", "super(x)", "super(y)", "super(y,x)", "super(x,x)", "super(x,y,x)"]
    mixes = ["", "prepend Swap", "include Swap; prepend Swap"]
    inputs = [[10, 20], [20, 10], [10], []]
    inputs.product(mixes, (0..3).to_a, actions).each do |args, mix, count, action|
      source = fixture(action, count, mix)
      model = Forwarding.new(source, "Child", :label, args)
      result = oracle(source, args)
      assert_equal result, model.outcome, [source, args].inspect
      fresh = slots(model)
      outcome = result.first == :returned ? ".returned #{result[1]}" : ".arityError #{result[1]} #{result[2]}"
      examples << "example : run code #{fresh} #{args} = #{outcome} := by decide"
      if prior
        prev, old = prior
        examples << "example : reuse code #{old} #{fresh} #{prev.inputs} #{args} = #{prev.reusable?(model)} := by decide"
      end
      if action == "super"
        same = Forwarding.new(source, "Child", :label, args)
        assert model.reusable?(same)
        examples << "example : reuse code #{fresh} #{fresh} #{args} #{args} = true := by decide"
        refute model.reusable?(Forwarding.new(source, "Child", :label, args + [30]))
        examples << "example : reuse code #{fresh} #{fresh} #{args} #{args + [30]} = false := by decide"
      end
      prior = [model, fresh]
    end
    replay(examples)
  end

  def replay(examples)
    code = @registry.values.map do |id, f|
      action = f.action == :explicit ? ".explicitArgs #{f.indices}" : ".#{f.action}"
      "  | #{id} => ⟨#{f.arity}, #{action}⟩"
    end
    Dir.mktmpdir do |dir|
      %w[Lookup Super Forward].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
      file = File.join(dir, "Replay.lean")
      File.write(file, ["import Forward", "open Forward", "def code : Nat → Frame", *code,
                        "  | _ => ⟨0, .finish⟩", *examples].join("\n"))
      runner = File.expand_path("../../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
      assert status.success?, log[0, 2000]
      refute_includes log, "sorryAx"
    end
  end

  def test_same_owner_and_argument_count
    read = ->(action, args) { Forwarding.new(fixture(action, 2), "Child", :label, args) }
    original = read.call("super", [10, 20])
    assert original.reusable?(read.call("super", [10, 20]))
    refute original.reusable?(read.call("super", [20, 10]))
    refute original.reusable?(read.call("super(y,x)", [10, 20]))
    assert_equal [:returned, [20, 10]], read.call("super(y,x)", [10, 20]).outcome
    assert_equal [:arity_error, 2, 0], read.call("super()", [10, 20]).outcome
  end

  def test_boundaries
    ["super(*x)", "super(**x)", "super(x) { y }", "super(x, 1)", "super(x + y)", "x = y; super"].each do |action|
      assert_raises(SourceLookup::Unsupported) { Forwarding.new(fixture(action, 2), "Child", :label, [1, 2]) }
    end
    ["x = compute", "x: compute", "*x", "x, &block"].each do |params|
      source = "class Child; def label(#{params}) = super; end"
      assert_raises(SourceLookup::Unsupported) { Forwarding.new(source, "Child", :label, []) }
    end
  end
end
