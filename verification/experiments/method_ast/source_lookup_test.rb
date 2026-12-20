# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "open3"
require "fileutils"
require_relative "source_lookup"

class SourceLookupTest < Minitest::Test
  MIXES = ["", "include Left, Right", "include Left; include Right",
           "prepend Left, Right", "prepend Left; prepend Right",
           "include Right; prepend Left", "include Wrapper", "prepend Wrapper"].freeze
  BODIES = ["", "def label = 4", "def label = 4; def label = 5",
            "def label = 4; remove_method :label", "undef_method :label"].freeze

  def fixture(mix, body, left)
    <<~RUBY
      module Left
        #{left}
      end
      module Right
        def label = 2
      end
      module Wrapper
        include Left
        prepend Right
      end
      class Parent
        def label = 3
      end
      class Child < Parent
        #{mix}
        #{body}
      end
    RUBY
  end

  # Only calls the fixed synthetic templates above. The extractor has
  # no execution path and receives no information from this oracle.
  def oracle(source)
    scope = Module.new
    scope.module_eval(source, "synthetic.rb", 1)
    klass = scope.const_get(:Child, false)
    names = scope.constants(false).to_h { |n| [scope.const_get(n, false), n.to_s] }
    order = klass.ancestors.take_while { _1 != Object }.map { names.fetch(_1) }
    object = klass.new
    begin
      value = object.public_send(:label)
      [order, names.fetch(object.method(:label).owner), value]
    rescue NoMethodError => e
      raise unless e.name == :label && e.receiver.equal?(object)
      [order, nil, nil]
    end
  end

  def test_reconstruction
    examples = []
    previous = nil
    MIXES.product(BODIES, ["", "def label = 1"]).each do |mix, body, left|
      source = fixture(mix, body, left)
      result = SourceLookup.read(source, "Child", :label)
      order, owner, value = oracle(source)
      assert_equal order, result.slots.map(&:owner), source
      assert_equal [owner], [result.winner&.owner], source
      slots = result.slots.map do |slot|
        case slot.kind
        when :body
          # The fixture labels each definition with a distinct integer.
          id = Integer(slot.definition.delete_prefix("def label = "))
          ".body #{id}"
        when :blocked then ".blocked"
        when :miss then ".miss"
        end
      end
      fresh = "[#{slots.join(', ')}]"
      if previous
        old, prior, index = previous
        reuse = prior.reusable?(result)
        examples << "example : Dispatch.reusable #{old} #{fresh} #{index} = #{reuse} := by decide"
      end
      previous = result.winner && [fresh, result, result.prefix.size - 1]
      expected = value ? "some #{value}" : "none"
      examples << "example : Lookup.resolve [#{slots.join(', ')}] = #{expected} := by decide"
    end
    assert_equal 70, examples.count { _1.include?("Dispatch.reusable") }
    replay(examples)
  end

  def replay(examples)
    Dir.mktmpdir do |dir|
      %w[Lookup Incremental Dispatch].each do |name|
        FileUtils.cp(File.join(__dir__, "#{name}.lean"), dir)
      end
      path = File.join(dir, "Replay.lean")
      File.write(path, ["import Dispatch", *examples].join("\n"))
      runner = File.expand_path("../../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", path)
      assert status.success?, log
      refute_includes log, "sorryAx"
    end
  end

  def diamond(left, right, parent, mix, mask)
    decl = ->(name, id, body) do
      "module #{name}; #{body}; #{mask[id] == 1 ? "def label = #{id}" : ""}\nend"
    end
    <<~RUBY
      #{decl.call("Shared", 0, "")}
      #{decl.call("Extra", 1, "")}
      #{decl.call("Left", 2, left)}
      #{decl.call("Right", 3, right)}
      class Parent
        #{parent}
        def label = 4
      end
      class Child < Parent
        #{mix}
      end
    RUBY
  end

  def test_diamonds
    paths = ["include Shared", "include Shared, Extra", "include Extra, Shared"]
    mixes = ["include Left, Right", "include Left; include Right",
             "include Left; include Right; include Left"]
    check_paths(paths, ["", "include Shared"], mixes, repeated_count: 0)
  end

  def test_mixed_diamonds
    paths = ["include Shared", "prepend Shared", "include Shared; prepend Shared"]
    mixes = ["include Left; prepend Right", "prepend Right; include Left",
             "include Left; prepend Left", "prepend Left; prepend Left",
             "include Left, Right; prepend Right, Left"]
    check_paths(paths, ["", "include Shared", "prepend Shared"], mixes, repeated_count: 1872)
  end

  def check_paths(paths, parents, mixes, repeated_count:)
    examples = {}
    repeated = 0
    paths.product(paths, parents, mixes, (0...16).to_a).each do |args|
      source = diamond(*args)
      result = SourceLookup.read(source, "Child", :label)
      order, owner, value = oracle(source)
      assert_equal order, result.slots.map(&:owner), source
      repeated += 1 if order.uniq != order
      assert_equal owner, result.winner&.owner, source
      slots = result.slots.map do |slot|
        slot.definition ? ".body #{Integer(slot.definition.delete_prefix("def label = "))}" : ".miss"
      end
      assert_equal ".body #{value}", slots.find { _1 != ".miss" }, source
      examples["example : Lookup.resolve [#{slots.join(', ')}] = some #{value} := by decide"] = true
    end
    assert_equal repeated_count, repeated
    replay(examples.keys)
  end

  def test_shared_body_change_invalidates_only_when_reached
    [1, 5].each do |mask|
      source = diamond("include Shared", "include Shared", "", "include Left; include Right", mask)
      changed = source.sub("def label = 0", "def label = 7")
      old = SourceLookup.read(source, "Child", :label)
      fresh = SourceLookup.read(changed, "Child", :label)
      assert_equal %w[Child Right Left Shared Parent], old.slots.map(&:owner)
      assert_equal mask == 5, old.reusable?(fresh)
      assert_equal old.reusable?(fresh), oracle(source).last == oracle(changed).last
    end
  end

  def test_crossing_duplicates_never_move_the_cursor_back
    source = <<~RUBY
      module First; end
      module Second; end
      module Tail; end
      module Group; include Second, First, Tail; end
      class Child
        include First, Second
        include Group
      end
    RUBY
    order = %w[Child Group First Second Tail]
    assert_equal order, oracle(source).first
    assert_equal order, SourceLookup.read(source, "Child", :label).slots.map(&:owner)
  end

  def test_super_visits_both_occurrences
    { "include M; prepend M" => %w[M Child M Parent],
      "prepend M; include M" => %w[M Child Parent] }.each do |mix, order|
      source = <<~RUBY
        module M
          def label = [:m, *super]
        end
        class Parent
          def label = [:parent]
        end
        class Child < Parent
          #{mix}
        end
      RUBY
      result = SourceLookup.read(source, "Child", :label)
      actual, owner, trace = oracle(source)
      assert_equal order, actual
      assert_equal actual, result.slots.map(&:owner)
      assert_equal owner, result.winner.owner
      assert_equal trace, result.slots.filter_map { _1.owner.downcase.to_sym if _1.definition }
    end
  end

  def test_include_graphs
    check_graphs(false)
  end

  def test_mixed_graphs
    check_graphs(true)
  end

  def check_graphs(mixed)
    repeated = 0
    random = Random.new(123)
    bodies = Random.new(345)
    10_000.times do
      names = []
      source = +""
      %w[A B C D E F G H I J Parent Child].each do |name|
        klass = %w[Parent Child].include?(name)
        source << "#{klass ? "class" : "module"} #{name}#{name == "Child" ? " < Parent" : ""}\n"
        random.rand(0..4).times do
          next if names.empty?
          operation = mixed && random.rand(2).zero? ? "prepend" : "include"
          group = names.sample(random.rand(1..3), random: random)
          source << "#{operation} #{group.join(", ")}\n"
        end
        if mixed && bodies.rand(3).zero?
          source << "def label = #{klass ? (name == "Child" ? 12 : 11) : name.ord}\n"
        end
        names << name unless klass
        source << "end\n"
      end
      order, owner, value = oracle(source)
      repeated += 1 if order.uniq != order
      result = SourceLookup.read(source, "Child", :label)
      assert_equal order, result.slots.map(&:owner), source
      if mixed
        assert_equal [owner, value], [result.winner&.owner, result.winner&.definition&.split&.last&.to_i], source
      end
    end
    assert_equal (mixed ? 6797 : 0), repeated
  end

  def test_static_invalidation
    source = fixture("include Left", "", "def label = 1")
    read = ->(s) { SourceLookup.read(s, "Child", :label) }
    prior = read.call(source)
    assert prior.reusable?(read.call(source.sub("label = 3", "label = 8")))
    refute prior.reusable?(read.call(source.sub("label = 1", "label = 9")))
    refute prior.reusable?(read.call(fixture("include Left", "def label = 7", "def label = 1")))
    refute prior.reusable?(read.call(source.sub("Child < Parent", "Child < Parent; prepend Right")))
  end

  def test_unsupported_and_no_execution
    ["include build_module", "include Left if enabled", "prepend build_module",
     "include Wrapper do end", "include Missing", "private", "def self.label = 1",
     "define_method(:label) { 1 }", "include Left; raise 'executed'"].each do |statement|
      assert_raises(SourceLookup::Unsupported, statement) do
        SourceLookup.read(fixture(statement, "", ""), "Child", :label)
      end
    end
    assert_raises(SourceLookup::Unsupported) do
      SourceLookup.read("class C; end; class C; end", "C", :label)
    end
    assert_raises(SourceLookup::Unsupported) do
      SourceLookup.read("class C\n def label = <<~TXT\nhello\nTXT\nend", "C", :label)
    end
    safe = SourceLookup.read('class C; def label = raise("executed"); end', "C", :label)
    assert_equal "C", safe.winner.owner
  end
end
