# frozen_string_literal: true

require "minitest/autorun"
require "fileutils"
require "tmpdir"
require "open3"
require_relative "source_lookup"
require_relative "dispatch_cache"

class SuperTest < Minitest::Test
  # IDs identify fixed definitions. Only 1 and 2 continue.
  def fixture(mix, middle, terminal, tail)
    <<~RUBY
      module M
        def label = [1, *super]
      end
      module N
        def label = [2, *super()]
      end
      class Base
        def label = [#{tail}]
      end
      class Parent < Base
        #{terminal}
      end
      class Child < Parent
        #{mix}
        #{middle}
      end
    RUBY
  end

  def test_static_and_lean_against_ruby
    examples = ["open SuperLookup", "def calls (n : Nat) := n == 1 || n == 2"]
    previous = nil
    mixes = ["include M; prepend M", "prepend M; include M", "include N; prepend M",
             "prepend M; prepend N", "include M; include N", "prepend M"]
    parents = ["def label = [3]", "def label = [4]", "", "undef_method :label"]
    mixes.product(["", "def label = [5]"], parents, [6, 7]).each do |args|
      source = fixture(*args)
      result = SourceLookup.read(source, "Child", :label)
      scope = Module.new
      scope.module_eval(source)
      object = scope.const_get(:Child, false).new
      actual = begin
        object.label
      rescue NoMethodError => e
        raise unless e.name == :label && e.receiver.equal?(object)
        nil
      end
      id = ->(s) { Integer(s.definition[/\[(\d+)/, 1]) }
      assert_equal [actual], [result.path&.map(&id)], source
      slots = result.slots.map { |s| s.definition ? ".body #{id.call(s)}" : ".#{s.kind}" }
      fresh = "[#{slots.join(', ')}]"
      expected = actual ? "some [#{actual.join(', ')}]" : "none"
      examples << "example : path calls #{fresh} = #{expected} := by decide"
      if previous
        old, prior = previous
        examples << "example : reuse calls #{old} #{fresh} = #{prior.reusable?(result)} := by decide"
      end
      previous = [fresh, result]
    end
    Dir.mktmpdir do |dir|
      %w[Lookup Super].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
      file = File.join(dir, "Replay.lean")
      File.write(file, ["import Super", *examples].join("\n"))
      runner = File.expand_path("../../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
      assert status.success?, log
      refute_includes log, "sorryAx"
    end
  end

  def test_runtime_invalidation_with_unchanged_first_method
    base = Class.new { def label = [6] }
    parent = Class.new(base) { def label = [3] }
    mod = Module.new { def label = [1, *super] }
    child = Class.new(parent).include(mod).prepend(mod)
    obj = child.new
    cache = DispatchCache.new(obj, :label)
    first = obj.method(:label)
    check = lambda do |expected|
      assert_equal first, obj.method(:label)
      assert_equal expected, cache.check { |method| method.call }
      assert_equal obj.label, cache.entry.proof
    end
    check.call(:checked)
    assert_equal [1, 1, 3], cache.entry.proof
    check.call(:reused)
    base.define_method(:label) { [7] }
    check.call(:reused)
    parent.define_method(:label) { [4] }
    check.call(:checked)
    child.define_method(:label) { [5] }
    check.call(:checked)
    child.send(:remove_method, :label)
    check.call(:checked)
    parent.send(:undef_method, :label)
    assert_equal first, obj.method(:label)
    assert_equal :unresolved, cache.check { flunk "blocked super" }
    assert_nil cache.entry
  end
end
