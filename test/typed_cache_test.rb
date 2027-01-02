# frozen_string_literal: true

require "test_helper"

# Tests for Sigfactory::TypedCache: rewriting literal-key memoizing cache
# calls on a private cache instance into per-key memoized instance variables.
class TypedCacheTest < Minitest::Test
  PROBLEM = <<~RUBY
    class Cache
      def initialize = @values = {}

      def fetch(key) = @values[key] ||= yield
    end

    class Shop
      def initialize = @cache = Cache.new

      def size = @cache.fetch("size") { 3 }
      def motto = @cache.fetch("motto") { "fresh tea" }
    end
  RUBY

  def test_rewrites_distinct_keys_to_distinct_ivars_without_hardcoded_names
    source = PROBLEM
      .gsub("Cache", "MemoStore")
      .gsub("fetch", "memo")
      .gsub("@values", "@table")
      .gsub("Shop", "Storefront")
      .gsub("@cache", "@store")

    rewritten = Sigfactory::TypedCache.of({ "lib/app.rb" => source }).fetch("lib/app.rb")
    assert_equal source.lines.size, rewritten.lines.size
    assert_includes rewritten, "(@__sf_c0_0 ||= (3))"
    assert_includes rewritten, '(@__sf_c0_1 ||= ("fresh tea"))'
  end

  def test_maps_shared_key_to_same_ivar
    shared = PROBLEM.sub('"motto"', '"size"')
    rewritten = Sigfactory::TypedCache.of({ "lib/app.rb" => shared }).fetch("lib/app.rb")
    assert_includes rewritten, "(@__sf_c0_0 ||= (3))"
    assert_includes rewritten, '(@__sf_c0_0 ||= ("fresh tea"))'
    refute_includes rewritten, "@__sf_c0_1"
  end

  def test_distinguishes_string_and_symbol_keys
    source = PROBLEM.sub('"motto"', ":size")
    rewritten = Sigfactory::TypedCache.of({ "lib/app.rb" => source }).fetch("lib/app.rb")
    assert_includes rewritten, "@__sf_c0_0"
    assert_includes rewritten, "@__sf_c0_1"
  end

  def test_refuses_unsafe_caches_and_owners
    cases = {
      "non-literal key" => PROBLEM.sub('"motto"', "key"),
      "missing block" => PROBLEM.sub('{ "fresh tea" }', ""),
      "escaping cache ivar" => PROBLEM.sub("  def motto", "  attr_reader :cache\n  def motto"),
      "cache passed to helper" => PROBLEM.sub('def motto = @cache.fetch("motto") { "fresh tea" }', "def motto = peek(@cache)"),
      "extra cache method" => PROBLEM.sub("  def fetch", "  def put(k, v) = @values[k] = v\n  def fetch"),
      "block local write" => PROBLEM.sub('{ "fresh tea" }', '{ x = 1; "fresh tea" }'),
      "return in block" => PROBLEM.sub('{ "fresh tea" }', '{ return "fresh tea" }'),
      "Hash#[] overridden" => "class Hash\n  def [](k) = 1\nend\n#{PROBLEM}",
      "Hash#[]= overridden" => "class Hash\n  def []=(k, v) = v\nend\n#{PROBLEM}",
      "cache subclassed" => "#{PROBLEM}\nclass SubCache < Cache\nend\n",
      "owner subclassed" => "#{PROBLEM}\nclass SubShop < Shop\nend\n",
      "owner reopened" => "#{PROBLEM}\nclass Shop\nend\n",
      "instance_variable_get present" => "#{PROBLEM}\nShop.new.instance_variable_get(:@cache)\n",
      "key?-based cache not ||=" => PROBLEM.sub("@values[key] ||= yield", "return @values[key] if @values.key?(key); @values[key] = yield"),
      "nested cache fetch inside block" => PROBLEM.sub('{ "fresh tea" }', '{ @cache.fetch("inner") { "x" } }'),
      "multiline block skipped leaves owner whole" => PROBLEM.sub('{ "fresh tea" }', "do\n    \"fresh tea\"\n  end"),
      "escaped string key refused" => PROBLEM.sub('"motto"', '"\u0078"'),
      "invalid utf8 escape key refused" => PROBLEM.sub('"motto"', '"\xFFa"'),
      "include module inside owner" => PROBLEM.sub("  def size", "  include M\n  def size"),
      "Object touches cache ivar" => "class Object\n  def leak = @cache\nend\n#{PROBLEM}",
      "Class.new(Shop)" => "#{PROBLEM}\nSub = Class.new(Shop)\n",
      "constant alias to Hash" => "MyHash = Hash\n#{PROBLEM}",
      "constant alias to Cache" => "MyCache = Cache\n#{PROBLEM}",
      "dynamic private argument" => "class Hash\n  m = :[]\n  private m\nend\n#{PROBLEM}",
      "conditional initialize override" => PROBLEM.sub("  def size", "  if true; def initialize = nil; end\n  def size"),
      "nested class inside owner" => PROBLEM.sub("  def size", "  class Inner; end\n  def size"),
      "remove_instance_variable" => "#{PROBLEM}\nShop.new.remove_instance_variable(:@cache)\n",
      "freeze called" => "#{PROBLEM}\nShop.new.freeze\n",
      "one-line rescue block" => PROBLEM.sub('{ "fresh tea" }', 'do 1; rescue; 2; end'),
      "defined? inside block" => PROBLEM.sub('{ "fresh tea" }', '{ defined?(@cache) }'),
      "Class#new overridden" => "class Class\n  def new(*) = Object.new\nend\n#{PROBLEM}"
    }

    cases.each do |why, source|
      assert_empty Sigfactory::TypedCache.of({ "lib/app.rb" => source }), why
    end
  end
end
