# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/cli"
require "sigfactory/refusals/rest_key_types"

# A key that is no Symbol, in a call without braces, where `**rest` takes it.
class RestKeyTypesTest < Minitest::Test
  # Each line with what Ruby does with it, for a library whose signature is
  # right about its methods.
  LIBRARY = <<~RUBY
    class Commands
      def self.map(mappings = nil, **kw) = [mappings, kw]
      def self.sized(size: 1, **rest) = [size, rest]
      def self.named(size: 1) = size
      def self.symbol(name) = name.id2name
      def self.numbers(**counts) = counts
    end
  RUBY
  SIGNATURE = <<~RBS
    class Commands
      def self.map: (?untyped mappings, **untyped kw) -> untyped
      def self.sized: (?size: Integer, **untyped) -> untyped
      def self.named: (?size: Integer) -> untyped
      def self.symbol: (Symbol) -> untyped
      def self.numbers: (**Integer) -> untyped
    end
  RBS
  TAKEN = [%(map "--version" => :version), %(map(%w[-v --version] => :version)), %(map("-v" => :version, help: :help)), %(sized(1 => 2)), %(sized("color" => 2)),
    %(map(nil => 1)), %(numbers("a" => 1))].freeze
  REFUSED = [%(named("size" => 1)), %(named("other" => 1)), %(sized("size" => 1)), %(symbol("a" => 1)), %(symbol({ "a" => 1 })), %(numbers("a" => "b")), %(own("a" => 1))].freeze

  def test_ruby_takes_the_keys_that_are_not_refused
    library = Module.new { module_eval(LIBRARY) }.const_get(:Commands)
    TAKEN.each { |call| library.instance_eval(call) }
    REFUSED.first(2).each { |call| assert_raises(ArgumentError, call) { library.instance_eval(call) } }
    REFUSED[3, 2].each { |call| assert_raises(NoMethodError, call) { library.instance_eval(call) } }
  end

  def test_the_check_refuses_only_the_keys_that_ruby_or_the_app_may_not_take
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "sig")])
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      File.write(File.join(dir, "tool.gemspec"), %(Gem::Specification.new { |s| s.name = "tool"; s.version = "1"; s.files = [] }\n))
      File.write(File.join(dir, "sig/commands.rbs"), SIGNATURE + "class Tool < Commands\n  def self.own: (**untyped) -> untyped\nend\n")
      lines = ["class Tool < Commands", "  def self.own(**attrs) = attrs.each_key { |key| key.to_proc }", *TAKEN.map { "  #{_1}" }, *REFUSED.map { "  #{_1}" }, "end"]
      File.write(File.join(dir, "lib/tool.rb"), lines.join("\n") + "\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      refused = out.lines.filter_map { Integer($1) if _1 =~ /tool\.rb:(\d+):/ }.uniq.map { lines.fetch(_1 - 1).strip }
      assert_equal REFUSED, refused, out + err
    end
  end
end
