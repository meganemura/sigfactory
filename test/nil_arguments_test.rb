# frozen_string_literal: true

require "test_helper"
require "sigfactory/project"
require "sigfactory/scarp_project"

# A call that the checker refuses only for a value that may be nil gives,
# when it gives anything, what Ruby's signature of the method says.
class NilArgumentsTest < Minitest::Test
  N = Sigfactory::NilArguments

  def test_a_plain_value_that_may_be_nil
    ["(::String | nil)", "(nil | ::String)", "::Integer?", "nil", "(::String | ::Symbol | nil)"].each { assert N.plain?(_1), _1 }
    # A value that is no nil says that the signature or the code is wrong.
    ["::String", "(::Object | nil)", "(::ActiveSupport::Duration | nil)", "(::Array[::String] | nil)", "untyped"].each { refute N.plain?(_1), _1 }
  end

  CODE = <<~RUBY
    class Shop
      def name = ["a", nil].first
      def number = [1, nil].first
      def path = File.join(name, "a")
      def pattern = Regexp.escape(name)
      def waited = (@waited = Process.waitpid(number, 1))
      def stars = "*" * number
      def drawn = Random.rand(number)
      def sum = 1 + number
      def spot = [Object.new, nil].first
      def odd = File.join(spot, "a")
      def cleaned = Cleaner.clean(name)
      def same = Date.new(2020) === name
      def timed = File.open(name) { |file| file.size }
      def most = [1, 2].max(number)
    end
    class Cleaner
      def self.clean(text) = text
    end
  RUBY

  SIG = <<~RBS
    class Shop
      @waited: untyped
      def name: () -> untyped
      def number: () -> untyped
      def path: () -> untyped
      def pattern: () -> untyped
      def waited: () -> untyped
      def stars: () -> untyped
      def drawn: () -> untyped
      def sum: () -> untyped
      def spot: () -> untyped
      def odd: () -> untyped
      def cleaned: () -> untyped
      def same: () -> untyped
      def timed: () -> untyped
      def most: () -> untyped
    end
    class Cleaner
      def self.clean: (String) -> String
    end
  RBS

  # The first three stand in the signature as the rounds write them.
  DECIDED = { "name" => "String?", "number" => "Integer?", "spot" => "Object?" }.freeze

  def test_a_call_refused_for_nil_gives_what_ruby_declares
    Dir.mktmpdir do |dir|
      sig = DECIDED.reduce(SIG) { |text, (name, type)| text.sub("def #{name}: () -> untyped", "def #{name}: () -> #{type}") }
      File.write(File.join(dir, "shop.rb"), CODE)
      File.write(File.join(dir, "shop.rbs"), sig)
      File.write(File.join(dir, "Steepfile"), "target :app do\n  library 'date'\n  check 'shop.rb'\n  signature 'shop.rbs'\nend\n")
      [Sigfactory::Project, Sigfactory::ScarpProject].each do |project|
        opened = project.new(dir)
        opened.reading([])
        found = opened.results.to_h { [_1.name, _1.body] }
        assert_equal({ "path" => "::String", "pattern" => "::String", "waited" => "::Integer", "stars" => "::String" },
                     found.slice("path", "pattern", "waited", "stars"), project.name)
        # Two overloads, a value of another class, a method that is no
        # method of Ruby's, a result that the block makes, and a nil that
        # stands for no argument.
        assert_equal(%w[untyped], found.slice("drawn", "sum", "odd", "cleaned", "same", "timed", "most").values.uniq, project.name)
        assert_equal(%w[::Integer], opened.assignments.map(&:type), project.name)
      end
    end
  end
  # A nil that no type shows comes back too, and only a method of Ruby's is
  # taken for one: what the app's own `summarize` gives, its body says.
  def test_a_method_that_gives_an_untyped_argument_back
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "shop.rb"), "class Shop\n  def given = [].first\n  def tag = Shop.yaml_tag(given)\n  def told = Shop.summarize(given)\n  def self.summarize(text) = text.to_s\nend\n")
      File.write(File.join(dir, "shop.rbs"), "class Shop\n  def given: () -> untyped\n  def tag: () -> untyped\n  def told: () -> untyped\n  def self.summarize: (untyped) -> String\nend\n")
      File.write(File.join(dir, "Steepfile"), "target :app do\n  library 'psych'\n  check 'shop.rb'\n  signature 'shop.rbs'\nend\n")
      [Sigfactory::Project, Sigfactory::ScarpProject].each do |project|
        opened = project.new(dir)
        opened.reading([])
        found = opened.results.to_h { [_1.name, _1.body] }
        assert_equal({ "tag" => "untyped", "told" => "::String" }, found.slice("tag", "told"), project.name)
      end
    end
  end
  # A connection has no port of its own before it starts, whatever Ruby's
  # signature says.
  def test_a_reader_that_gives_nil_against_its_signature
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "shop.rb"), "require \"net/http\"\nclass Shop\n  def spot = Net::HTTP.new(\"shop.example\").local_port\n  def port = Net::HTTP.new(\"shop.example\").port\nend\n")
      File.write(File.join(dir, "shop.rbs"), "class Shop\n  def spot: () -> untyped\n  def port: () -> untyped\nend\n")
      File.write(File.join(dir, "Steepfile"), "target :app do\n  library 'net-http'\n  check 'shop.rb'\n  signature 'shop.rbs'\nend\n")
      [Sigfactory::Project, Sigfactory::ScarpProject].each do |project|
        opened = project.new(dir)
        opened.reading([])
        found = opened.results.to_h { [_1.name, _1.body] }
        assert_equal({ "spot" => "untyped", "port" => "::Integer" }, found.slice("spot", "port"), project.name)
      end
    end
  end
end
