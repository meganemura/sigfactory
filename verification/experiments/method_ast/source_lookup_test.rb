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
    ["include build_module", "include Left if enabled", "include Left; include Left",
     "include Wrapper; include Left", "include Missing", "private", "def self.label = 1",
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
