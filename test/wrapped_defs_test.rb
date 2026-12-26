# frozen_string_literal: true

require "test_helper"

# A def that is an argument of a call, in a project whose text is all there is.
class WrappedDefsTest < Minitest::Test
  LABELS = <<~RUBY
    class Labels
      extend Slow
      memoize def total(rate = 1) = 2
      private memoize def tax(rate) = rate.to_s
      memoize private def fee(rate) = rate.to_s
      private def sum(rate) = rate.to_s
      memoize def self.all = 1
      later memoize(def names = [], 1)
      def a = total + self.class.all
      def b = tax(1) + fee(1)
      def c = sum(1)
      def d = totl
    end
  RUBY

  def test_the_call_gets_a_method_that_is_there
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n", "lib/labels.rb" => LABELS }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      written = File.read(File.join(root, "sig/sigfactory/labels.rbs")).lines.grep(/\bdef /).map { _1.strip.sub(" ?{ (?) -> untyped }", "") }
      # What the call leaves in the def's place may give anything, and calls the def with anything.
      assert_equal ["def a: () -> untyped", "def b: () -> untyped", "def c: () -> ::String", "def d: () -> untyped", "private def fee: (untyped rate) -> untyped", "def names: () -> untyped",
                    "private def sum: (::Integer rate) -> ::String", "private def tax: (untyped rate) -> untyped", "def total: (?untyped rate) -> untyped", "def self.all: () -> untyped"], written
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      assert_equal %w[totl], out.scan(/`::Labels` does not have method `(\w+)`/).flatten, out
      refute_match(/is not declared in RBS/, out)
    end
  end

  def test_a_call_that_only_sets_the_visibility_takes_none
    text = "class A\n  private def a = 1\n  memoize private def b = 1\n  other.memoize def c = 1\n  memoize :d, def e = 1\n  private_class_method def self.f = 1\nend\n"
    assert_equal({ 3 => "memoize", 5 => "memoize" }, Sigfactory::Outline.wrapped(text))
  end
end
