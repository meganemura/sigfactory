# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/cli"
require "sigfactory/refusals/rest_key_types"

# A key that is no Symbol, in a call without braces, where the method keeps
# its `**rest` as a table.
class RestKeyTypesTest < Minitest::Test
  # The bodies of Thor 1's `map` and of the lookup that each command runs, and
  # methods that do other things with a rest.
  LIBRARY = <<~RUBY
    class Thor
      def self.map(mappings = nil, **kw)
        @map ||= {}
        (mappings ? kw.merge!(mappings) : kw).each { |key, value| key.respond_to?(:each) ? key.each { @map[_1] = value } : @map[key] = value }
      end
      def self.find(name) = @map.keys.select { |key| key[0, name.length] == name }
      def self.opened(**options) = read(**options)
      def self.read(headers: false) = headers
      def self.named(size: 1) = size
    end
  RUBY
  SIGNATURE = <<~RBS
    class Thor
      def self.map: (?untyped mappings, **untyped kw) -> untyped
      def self.opened: (**untyped options) -> untyped
      def self.named: (?size: Integer) -> untyped
    end
    class Tool < Thor
    end
    class Other
      def self.map: (**untyped) -> untyped
    end
  RBS
  TAKEN = [%(map "--version" => :version), %(map(%w[-v --version] => :version)), %(map("-v" => :version, help: :help)), %(map([:help, "-h"] => :help)),
    %(map({ "-v" => :version }, "--version" => :version))].freeze
  REFUSED = [%(opened("headers" => true)), %(named("size" => 1)), %(Other.map("a" => 1)), %(map("-v" => :version); Other.map("a" => 1)), %(map("-x" => nmae)),
    *RAISING = [%(map "-v", "--version" => :version), %(map %w[-v], "--version" => :version), %(map(nil => :version)), %(map(ENV["FLAG"] => :version)), %(map(["-v", nil] => :version)),
      %(map(1.5 => :version)), %(map(true => :version))]].freeze

  def test_ruby_takes_the_keys_that_are_not_refused
    library = Module.new { module_eval(LIBRARY) }.const_get(:Thor)
    TAKEN.each { |call| library.instance_eval(call) }
    library.find("version")
    REFUSED.first(2).each { |call| assert_raises(ArgumentError, call) { library.instance_eval(call) } }
    RAISING.each do |call|
      library.instance_variable_set(:@map, nil)
      assert_raises(TypeError, NoMethodError, call) { [library.instance_eval(call), library.find("version")] }
    end
  end

  def refused(lines)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "sig")])
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      File.write(File.join(dir, "tool.gemspec"), %(Gem::Specification.new { |s| s.name = "tool"; s.version = "1"; s.files = [] }\n))
      File.write(File.join(dir, "sig/thor.rbs"), SIGNATURE)
      File.write(File.join(dir, "lib/tool.rb"), lines.join("\n") + "\n")
      _, out = Shop.sigfactory(dir, "check", "--no-baseline")
      out.lines.filter_map { Integer($1) if _1 =~ /tool\.rb:(\d+):/ }.uniq.map { lines.fetch(_1 - 1).strip }
    end
  end

  def test_the_check_takes_them_for_the_method_that_keeps_them
    assert_equal REFUSED, refused(["class Tool < Thor", *(TAKEN + REFUSED).map { "  #{_1}" }, "end"])
  end

  def test_a_method_of_the_app_under_the_name_keeps_the_refusal
    assert_equal [TAKEN.first], refused(["class Tool < Thor", "  def self.map(**names) = read(**names)", TAKEN.first, "end"]) & TAKEN
  end
end
