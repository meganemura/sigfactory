# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require "fileutils"
require_relative "dispatch_cache"

class DispatchTest < Minitest::Test
  # Build a known lookup chain independently of the cache. IDs belong to
  # definitions, including replacements on the same owner.
  def install(owner, id)
    owner.define_method(:label) { id }
    @slots[owner] = ".body #{id}"
  end

  def setup
    @slots = {}
    @base = Class.new
    @mixin = Module.new
    install(@base, 9)
    install(@mixin, 1)
    @klass = Class.new(@base).include(@mixin)
    @receiver = @klass.new
    @cache = DispatchCache.new(@receiver, :label)
    @examples = []
  end

  def observe(expected)
    chain = @receiver.singleton_class.ancestors
    slots = chain.map { @slots.fetch(_1, ".miss") }
    fresh = "[#{slots.join(', ')}]"
    cold = @receiver.public_send(:label) if @receiver.respond_to?(:label)
    actual = @cache.check { |selected| selected.call }
    assert_equal expected, actual
    assert_equal [cold], [@cache.entry&.proof]
    if @prior
      old, index, id = @prior
      @examples << "example : Dispatch.reusable #{old} #{fresh} #{index} = #{actual == :reused} := by decide"
      result = cold ? "some #{cold}" : "none"
      @examples << "example : Dispatch.update #{old} #{fresh} #{index} #{id} = #{result} := by decide"
    end
    @prior = nil
    return unless cold
    index = chain.index(@cache.entry.method.owner)
    @examples << "example : Lookup.accepts #{fresh} #{index} #{cold} = true := by decide"
    @prior = [fresh, index, cold]
  end

  def test_warm_results_match_cold_dispatch_and_lean
    observe(:checked)
    observe(:reused)
    install(@base, 8)
    observe(:reused)
    install(@klass, 2)
    observe(:checked)
    install(@klass, 3)
    observe(:checked)
    @klass.send(:remove_method, :label)
    @slots.delete(@klass)
    observe(:checked)
    @klass.send(:undef_method, :label)
    @slots[@klass] = ".blocked"
    observe(:unresolved)
    install(@klass, 4)
    observe(:checked)
    front = Module.new
    install(front, 5)
    @klass.prepend(front)
    observe(:checked)
    install(@receiver.singleton_class, 6)
    observe(:checked)
    Dir.mktmpdir do |dir|
      %w[Incremental Lookup Dispatch].each do |name|
        FileUtils.cp(File.join(__dir__, "#{name}.lean"), dir)
      end
      path = File.join(dir, "Replay.lean")
      File.write(path, ["import Dispatch", *@examples].join("\n"))
      runner = File.expand_path("../../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", path)
      assert status.success?, log
      refute_includes log, "sorryAx"
    end
  end

  def test_override_invalidates_a_body_specific_proof
    reviewed = @receiver.method(:label)
    verify = ->(selected) { :original_proof if selected == reviewed }
    assert_equal :checked, @cache.check(&verify)
    @klass.define_method(:label) { nil }
    assert_equal :rejected, @cache.check(&verify)
    assert_nil @cache.entry
    @klass.send(:remove_method, :label)
    assert_equal :checked, @cache.check(&verify)
    assert_equal :original_proof, @cache.entry.proof
    @klass.send(:private, :label)
    assert_equal :unresolved, @cache.check(&verify)
    assert_nil @cache.entry
  end

  def test_failed_recheck_and_dynamic_fallback_do_not_retain_proof
    assert_equal :checked, @cache.check { :proof }
    assert_equal :reused, @cache.check { flunk "unchanged method rechecked" }
    install(@klass, 7)
    assert_raises(RuntimeError) { @cache.check { raise "certificate rejected" } }
    assert_nil @cache.entry
    assert_equal :checked, @cache.check { :replacement }
    @klass.send(:undef_method, :label)
    @klass.define_method(:respond_to_missing?) { |name, _| name == :label }
    @klass.define_method(:method_missing) { |name| name == :label ? 7 : super(name) }
    assert_equal 7, @receiver.label
    assert_equal :unresolved, @cache.check { flunk "fallback used as a definition" }
    assert_nil @cache.entry
  end
end
