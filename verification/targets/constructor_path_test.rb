# frozen_string_literal: true

require "minitest/autorun"
require_relative "constructor_inventory"

class ConstructorPathTest < Minitest::Test
  MODEL = <<~SOURCE
    class GitBranchnameGenerator
      def initialize(username:, doc_path:)
        @username = username
        @doc_path = doc_path
      end
      def branchname = @username
    end
  SOURCE

  def audit(model, extra = "")
    reader = ConstructorPath.new
    ConstructorInventory.scan(ConstructorPath::MODEL, model, reader)
    ConstructorInventory.scan("lib/extra.rb", extra, reader)
    ConstructorInventory.scan(ConstructorPath::CALLER,
      "\n" * 11 + "GitBranchnameGenerator.new(username: u, doc_path: d)", reader)
    reader.events
  end

  def test_instance_methods_only
    assert_equal %w[.instanceDef .instanceDef .directNew], audit(MODEL)
  end

  def test_body_must_write_both_arguments_without_yielding
    ["yield", "@doc_path = username", "return nil"].each do |replacement|
      assert_raises(RuntimeError) { audit(MODEL.sub("@doc_path = doc_path", replacement)) }
    end
  end

  def test_subclass_can_turn_a_rejected_shape_into_an_entry
    extra = <<~SOURCE
      class Child < GitBranchnameGenerator
        def self.new(x) = super(username: x, doc_path: nil)
      end
    SOURCE
    scope = Module.new
    scope.module_eval(MODEL + extra)
    assert_equal 42, scope::Child.new(42).branchname
    assert_raises(RuntimeError) { audit(MODEL, extra) }
  end

  def test_same_shape_does_not_guarantee_same_values
    model = MODEL.sub("  def initialize", <<~SOURCE.chomp + "\n  def initialize")
      def self.new(username:, doc_path:) = super(username: 42, doc_path: doc_path)
    SOURCE
    scope = Module.new
    scope.module_eval(model)
    assert_equal 42, scope::GitBranchnameGenerator.new(username: "safe", doc_path: nil).branchname
    assert_raises(RuntimeError) { audit(model) }
  end

  def test_rejects_unclassified_routes_before_digest_comparison
    ["class GitBranchnameGenerator; end", "AliasName = GitBranchnameGenerator",
     "GitBranchnameGenerator.extend(Factory)", "class Class; end",
     "class << GitBranchnameGenerator; end", "GitBranchnameGenerator.allocate"].each do |extra|
      assert_raises(RuntimeError, extra) { audit(MODEL, extra) }
    end
    assert_raises(RuntimeError) { audit(MODEL.sub("  def initialize", "  extend Factory\n  def initialize")) }
    assert_raises(RuntimeError) { audit(MODEL.sub("doc_path:", "doc_path: nil")) }
  end
end
