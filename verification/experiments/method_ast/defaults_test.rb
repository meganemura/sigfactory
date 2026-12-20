# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require "fileutils"
require_relative "forward"

class DefaultsTest < Minitest::Test
  CHILDREN = ["x=10, y=11, k: 20, z: 21", "x, y=11, k:, z: 21", "x=10, y=nil, k: nil, z: 21"].freeze
  PARENTS = ["a=30, b=31, z: 41, k: 40", "a, b=31, z: 41, k:", "a=30, b=31, k: 40"].freeze
  CALLS = ["super", "super()", "super(x)", "super(k: k)", "super(k:)", "super(y, k: x, z: k)", "super(x, y, k: z)"].freeze
  KEYS = %i[k z extra].freeze

  def fixture(child, parent, call)
    <<~RUBY
      class Parent
        def label(#{parent}) = [a, b, #{parent.include?("z:") ? "z, " : ""}k]
      end
      class Child < Parent
        def label(#{child}) = #{call}
      end
    RUBY
  end

  def oracle(obj, values, keys)
    [:returned, obj.label(*values, **keys)]
  rescue ArgumentError => e
    case e.message
    when /wrong number of arguments/ then [:arity_error]
    when /missing keyword/ then [:missing_keyword]
    when /unknown keyword/ then [:unknown_keyword]
    else raise
    end
  end

  def token(value) = value.nil? ? 0 : value + 1

  def pairs(hash)
    "[" + hash.map { |key, v| "(#{KEYS.index(key)}, #{yield v})" }.join(", ") + "]"
  end

  def frame(f)
    kw = pairs(f.keywords) { |d| d == Forwarding::REQUIRED ? "none" : "some #{token(d)}" }
    action = case f.action
             when :finish then ".finish"
             when :forward then ".bare"
             when :explicit then ".send #{f.indices} #{pairs(f.named) { _1 }}"
             end
    "⟨⟨#{f.arity}, #{f.defaults.map { token(_1) }}, #{kw}⟩, #{action}⟩"
  end

  def test_lean_against_ruby
    examples = ["open Defaults"]
    counts = Hash.new(0)
    CHILDREN.product(PARENTS, CALLS).each_with_index do |(child, parent, call), i|
      source = fixture(child, parent, call)
      scope = Module.new
      scope.module_eval(source)
      obj = scope.const_get(:Child, false).new
      frames = Forwarding.new(source, "Child", :label, []).frames
      examples << "def chain#{i} : List Frame := [#{frames.map { frame(_1) }.join(', ')}]"
      [[], [1], [nil, 2], [1, 2, 3]].product([{}, { k: 3 }, { z: 4, k: nil }, { z: 5 }, { extra: 6 }]).each do |vs, kw|
        result = oracle(obj, vs, kw)
        counts[result.first] += 1
        predicted = Forwarding.new(source, "Child", :label, vs, kw).outcome
        predicted = [:arity_error] if predicted.first == :arity_error
        assert_equal result, predicted, [source, vs, kw].inspect
        outcome = case result.first
                  when :returned then ".returned #{result.last.map { token(_1) }}"
                  when :arity_error then ".failed .arity"
                  when :missing_keyword then ".failed .missing"
                  when :unknown_keyword then ".failed .unknown"
                  end
        args = "⟨#{vs.map { token(_1) }}, #{pairs(kw) { token(_1) }}⟩"
        examples << "example : run chain#{i} #{args} = #{outcome} := by decide"
      end
    end
    puts counts.inspect
    Dir.mktmpdir do |dir|
      %w[Lookup Super Forward Defaults].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
      path = File.join(dir, "Replay.lean")
      File.write(path, ["import Defaults", *examples].join("\n"))
      runner = File.expand_path("../../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", path)
      assert status.success?, log[0, 1800]
      refute_includes log, "sorryAx"
    end
  end

  def test_reuse_and_unsupported
    source = fixture(CHILDREN.first, PARENTS.first, "super")
    read = ->(src, kw) { Forwarding.new(src, "Child", :label, [], kw) }
    original = read.call(source, {})
    assert_equal [:returned, [10, 11, 21, 20]], original.outcome
    assert_equal [:returned, [30, 31, 41, 40]], read.call(source.sub("super", "super()"), {}).outcome
    refute original.reusable?(read.call(source, k: nil))
    refute original.reusable?(read.call(source.sub("k: 20", "k: 99"), {}))
    assert_raises(SourceLookup::Unsupported) { read.call(source.sub("z: 21", "z: k + 1"), {}) }
    assert_raises(SourceLookup::Unsupported) { read.call(source.sub("super", "super(**k)"), {}) }
    assert_raises(SourceLookup::Unsupported) { read.call("class Child; def label = []; end", k: 1).outcome }
  end
end
