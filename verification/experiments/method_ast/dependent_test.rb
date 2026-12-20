# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "open3"
require_relative "forward"

class DependentTest < Minitest::Test
  # Names are deliberately different from compiled slot numbers.
  IDS = { x: 8, y: 3, z: 6, k: 9, l: 4 }.freeze

  def fixture(params, call, simple)
    <<~RUBY
      class Parent
        def initialize(#{simple ? "a,b" : "a,b,c,k:,l:"}) = [#{simple ? "a,b" : "a,b,c,k,l"}]
      end
      class Child < Parent
        def initialize(#{params}) = #{call}
      end
    RUBY
  end

  # Only synthetic fixtures run. Capture parent locals on entry because
  # Class.new returns the instance, regardless of initialize's return.
  def oracle(source, args, kw, simple)
    scope = Module.new
    scope.module_eval(source)
    parent = scope.const_get(:Parent, false)
    child = scope.const_get(:Child, false)
    yield child if block_given?
    names = simple ? %i[a b] : %i[a b c k l]
    values = nil
    trace = TracePoint.new(:call) do |event|
      if event.defined_class == parent && event.method_id == :initialize
        values = names.map { |name| event.binding.local_variable_get(name) }
      end
    end
    trace.enable { child.new(*args, **kw) }
    values || raise("parent not reached")
  end

  def token(v)
    return nil if v.nil?
    v.is_a?(String) ? 100 : v
  end

  def lean(v) = v.nil? ? 0 : token(v) + 1

  def check_case(source, params, args, kw, simple)
    values = oracle(source, args, kw, simple)
    # Observe evaluation order in a second copy. Each wrapper returns
    # the parameter unchanged. The original copy is the value oracle.
    log = []
    instrumented = source.sub(params, params.gsub(/([yzkl])([=:])([xyzkl])/) do
      "#{$1}#{$2}record(:#{$1}, #{$3})"
    end)
    instrumented = instrumented.sub("class Child < Parent", "class Child < Parent\n def record(key, v) = (self.class::LOG << key; v)\n LOG = []")
    # Use an isolated log for each synthetic run.
    values2 = oracle(instrumented, args, kw, simple) { |klass| log = klass.const_get(:LOG) }
    assert_equal values, values2
    model = Forwarding.new(source, "Child", :initialize, args.map { token(_1) }, kw.transform_values { token(_1) })
    assert_equal [:returned, values.map { token(_1) }], model.outcome
    frame = model.frames.first
    keys = frame.keywords.keys
    names = simple ? %i[x y] : %i[x y z k l]
    defs = [Forwarding::REQUIRED, *frame.defaults, *frame.keywords.values]
    code = lambda do |compiled|
      names.zip(defs).map do |name, expr|
        read = expr == Forwarding::REQUIRED ? ".required" : ".read #{compiled ? expr.index : IDS.fetch(expr.name)}"
        "(#{IDS.fetch(name)}, #{read})"
      end.join(", ")
    end
    n = names.size - keys.size
    inputs = names.each_with_index.map do |name, i|
      if i < n
        i < args.size ? "some #{lean(args[i])}" : "none"
      else
        kw.key?(name) ? "some #{lean(kw[name])}" : "none"
      end
    end
    action = if frame.action == :forward
               ".bare"
             else
               pairs = frame.named.map { |k, index| "(#{IDS.fetch(k)}, #{index})" }
               "(.send #{frame.indices} [#{pairs.join(', ')}])"
             end
    expected = values.map { lean(_1) }
    sent = keys.zip(expected.drop(n)).map { |k, v| "(#{IDS.fetch(k)}, #{v})" }
    @checks << "example : compile [] [#{code.call(false)}] = [#{code.call(true)}] := by decide"
    run = "indexed [] [] [#{code.call(true)}] [#{inputs.join(', ')}]"
    @checks << "example : (#{run}).map Prod.snd = some #{log.map { IDS.fetch(_1) }} := by decide"
    @checks << "example : sendBound #{n} #{keys.map { IDS.fetch(_1) }} #{action} (#{run}) = " \
               "some ⟨#{expected.take(n)}, [#{sent.join(', ')}]⟩ := by decide"
  end

  def test_changed_reference_and_unsupported_defaults
    src = fixture("x,y=x,z=y,k:z,l:k", "super", false)
    read = ->(source) { Forwarding.new(source, "Child", :initialize, [7, 8]) }
    old = read.call(src)
    fresh = read.call(src.sub("z=y", "z=x"))
    refute old.reusable?(fresh)
    assert_equal [:returned, [7, 8, 8, 8, 8]], old.outcome
    assert_equal [:returned, [7, 8, 7, 7, 7]], fresh.outcome
    ["y=z", "y=x+1", "y=compute(x)"].each do |decl|
      assert_raises(SourceLookup::Unsupported) { read.call(src.sub("y=x", decl)) }
    end
  end

  def test_forwarding
    @checks = ["open Dependent"]
    ["ruby", 7, nil].each do |x|
      [[x], [x, nil], [x, 2]].each do |args|
        params = "x,y=x"
        check_case(fixture(params, "super", true), params, args, {}, true)
      end
      ["x,y=x,z=y,k:z,l:k", "x,y=x,z=x,k:y,l:z"].product(["super", "super(z,y,x,k: l,l: k)"]).each do |params, call|
        source = fixture(params, call, false)
        [[x], [x, nil], [x, 2], [x, 2, 3]].product([{}, { k: nil }, { l: 5 }, { l: 5, k: 4 }]).each do |args, kw|
          check_case(source, params, args, kw, false)
        end
      end
    end
    Dir.mktmpdir do |dir|
      %w[Lookup Super Forward Defaults Dependent].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
      file = File.join(dir, "Replay.lean")
      File.write(file, ["import Dependent", *@checks.uniq].join("\n"))
      runner = File.expand_path("../../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
      assert status.success?, log[0, 1500]
      refute_includes log, "sorryAx"
    end
  end
end
