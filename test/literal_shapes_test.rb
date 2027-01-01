# frozen_string_literal: true

require "test_helper"
require "securerandom"

# What the literal a method of Ruby is called with says of the elements it
# gives. Each line of RUNS runs in Ruby, and each of
# REFUSED raises there or stands for a mistake.
class LiteralShapesTest < Minitest::Test
  RUNS = <<~'RUBY'
    "3 red, 12 blue".scan(/\d+/).map(&:to_i).max
    "red blue".scan(/\w+/).each { |word| word.upcase }
    "red blue".scan(/\w+/) { |word| word.upcase }
    "red red".scan("red").map(&:upcase)
    "red=3".scan(/(\w)=/).flatten.map(&:upcase)
    "red=3".scan(/(\w)=/).map { |found| found[0].upcase }
    "red=3".scan(/(\w+)=(\w+)/).map { |key, value| key.upcase + value.upcase }
    "red=3".scan(/(\w+)=(\w+)/) { |key, value| key.upcase + value.upcase }
    [3, 5, 9].each_cons(2).map { |before, after| after - before }
    [3, 5, 9].each_cons(2) { |before, after| after - before }
    [3, 5, 9].combination(2).map { |one, other| one * other }
    [3, 5, 9].permutation(2) { |one, other| one * other }
    [3, 5, 9].each_slice(2).map { |left, right| left + (right || 0) }
    (0..60).step(15).map { |minute| minute * 60 }
    0.step(60, 15) { |minute| minute * 60 }
    CSV.parse("name,size\nred,3", headers: true).map { |row| row["name"] }
    CSV.parse("name,size\nred,3", headers: true, header_converters: :symbol).each { |row| row[:name] }
    CSV.parse("name,size\nred,3", headers: true) { |row| row["name"] }
    CSV.parse("name,size\nred,3").map { |row| row.first.to_s }
    CSV.parse("name;size\nred;3", col_sep: ";").size
    SecureRandom.random_bytes(4).unpack1("N").succ
    (byte = Random.bytes(1)) && byte.unpack1("C").succ
  RUBY

  REFUSED = <<~'RUBY'
    "red blue".scan(/\w+/).upcase
    "red blue".scan(/\w+/).map(&:upcaes)
    "red blue".scan(/\w+/).map { |word| word.upcaes }
    "red=3".scan(/(\w+)=(\w+)?/).map { |key, value| value.upcase }
    "red=3".scan(/(\w+)=|(\w+)/).map { |key, value| key.upcase }
    "red=3".scan(/(\w+)=(\w+)/).map { |key, value| value.upcaes }
    [3, 5, 9].each_cons(2).map { |before, after| after.succc }
    [3, 5, 9].each_cons(2).map { |before, after, last| last - before }
    [3, 5, 9].each_slice(2).map { |before, after| after - before }
    [3, 5, 9].combination(2).map { |one, other| other.succc }
    (0..60).step(15).map { |minute| minute.succc }
    (0..60).step(7.5).map { |minute| minute.succ }
    CSV.parse("name,size\nred,3", headers: true).map { |row| row.fecth("name") }
    CSV.parse("name,size\nred,3").map { |row| row["name"] }
    CSV.parse("name,size\nred,3").mpa(&:first)
    SecureRandom.random_bytes(3).unpack1("N").succ
    SecureRandom.random_bytes(4).unpack1("N").succc
    (byte = Random.bytes(1)) && byte.clear && byte.unpack1("C").succ
    (byte = Random.bytes(rand(2))) && byte.unpack1("C").succ
  RUBY

  def test_the_literal_says_what_the_elements_are
    lines = (RUNS + REFUSED).lines(chomp: true)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}end\nrequire \"csv\"\nrequire \"securerandom\"\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      refused = out.lines.grep(%r{\Alib/labels\.rb}).map { _1[/:(\d+):/, 1].to_i - 2 }.uniq
      assert_equal (RUNS.lines.size...lines.size).to_a, refused, out
    end
  end

  def test_each_line_that_is_let_through_runs
    # CSV is no part of a plain Ruby 4.0.
    RUNS.lines.grep_v(/CSV/).each { |line| eval(line) } # rubocop:disable Security/Eval, Style/EvalWithLocation
  end

  # Each use of unpack1 here is a different string unless the definition
  # and call share the local and nothing reassigns it between them.
  LOCAL = <<~'RUBY'
    s = +"YQ=="
    def s.unpack1(format, offset: 0) = 42
    s.unpack1("m").upcase
  RUBY

  INDIRECT = <<~'RUBY'
    coded = +"YQ=="
    coded.singleton_class.prepend(Decoder)
    def coded.unpack1(format, offset: 0) = 42
    coded.unpack1("m").even?
    early = +"YQ=="
    def early.unpack1(format, offset: 1.times { return "a" }) = 42
    early.unpack1("m").even?
  RUBY

  OTHER_LINE = <<~'RUBY'
    "YQ==".unpack1("m").upcase
    s = +"YQ=="
    def s.unpack1(format, offset: 0) = 42
    s.unpack1("m").succ
      .then { |x| x.upcase if x.respond_to?(:upcase) }
  RUBY

  NEIGHBORS = <<~'RUBY'
    require "csv"
    class Reader
      attr_reader :step, :unpack1
      attr_accessor :scan
      alias each_slice step
      def parse(text) = 0
    end
    module Helper
      def parse(text) = 0
      module_function :parse
    end
    module Loud
      def shout = 1
    end
    module Unused
      refine String do
        def unpack1(format, offset: 0) = 42
      end
    end
    class Integer
      def step(*args) = 42
    end
    module Decoder
      def unpack1(format, offset: 0) = "a"
    end
    coded = +"YQ=="
    coded.singleton_class.prepend(Decoder)
    def coded.unpack1(format, offset: 0) = 42
    coded.unpack1("m").upcase
    early = +"YQ=="
    def early.unpack1(format, offset: 1.times { return "a" }) = 42
    early.unpack1("m").upcase
    number = +"YQ=="
    def number.unpack1(format, offset: 0) = 42
    number.unpack1("m").succ
    word = +"YQ=="
    def word.unpack1(format, offset: 0) = "a"
    word.unpack1("m").upcase
    1.times do
      text = +"YQ=="
      def text.unpack1(format, offset: 0) = 42
    end
    1.times do
      text = +"YQ=="
      text.unpack1("m").upcase
    end
    class First
      @text = +"YQ=="
      def @text.unpack1(format, offset: 0) = 42
      TEXT = +"YQ=="
      def TEXT.unpack1(format, offset: 0) = 42
    end
    class Second
      @text = +"YQ=="
      @text.unpack1("m").upcase
      TEXT = +"YQ=="
      TEXT.unpack1("m").upcase
    end
    text = +"YQ=="
    def text.unpack1(format, offset: 0) = 42
    text = +"YQ=="
    text.unpack1("m").upcase
    text.extend(Loud)
    text.unpack1("m").upcase
    CSV.extend(Loud)
    CSV.parse("a,b").size
    CSV.extend(Helper)
    CSV.parse("a,b").size
    (0..60).step(15).map { |minute| minute * 60 }
  RUBY

  def test_a_local_can_have_its_own_unpack1
    error = assert_raises(NoMethodError) { eval(LOCAL) } # rubocop:disable Security/Eval, Style/EvalWithLocation
    assert_equal :upcase, error.name
    assert_equal 42, error.receiver
    out = checked("lib/other.rb" => OTHER_LINE, "lib/bad.rb" => LOCAL, "lib/neighbors.rb" => NEIGHBORS)
    refute_includes out, "lib/other.rb:", out
    assert_includes out, "lib/bad.rb:3:", out
  end

  def test_unrelated_definitions_and_indirect_results
    out = checked("lib/indirect.rb" => INDIRECT, "lib/good.rb" => NEIGHBORS)
    # The unused refinement already has a declaration warning on the base.
    assert_empty out.lines.grep(%r{\Alib/good\.rb:}).reject { _1.include?("Method `::Unused#unpack1` is not declared in RBS") }, out
    assert_includes out, "lib/indirect.rb:4:", out
    assert_includes out, "lib/indirect.rb:7:", out
  end

  def test_a_trace_can_replace_the_local_between_statements
    trace = <<~'RUBY'
      trace = TracePoint.new(:line) do |event|
        if event.path.end_with?("use.rb") && event.lineno == 3
          event.binding.local_variable_set(:s, +"YQ==")
        end
      end
      trace.enable
    RUBY
    out = checked("lib/trace.rb" => trace, "lib/use.rb" => LOCAL, "lib/reuse.rb" => LOCAL.sub("upcase", "even?"))
    refute_includes out, "lib/use.rb:3:", out
    assert_includes out, "lib/reuse.rb:3:", out
  end

  def test_integer_can_answer_a_name_missing_from_the_library
    ["def method_missing(name, *args) = name == :upcase ? 'A' : super",
     "method(:define_method).call(:upcase) { 'A' }",
     "define_method(['up', 'case'].join) { 'A' }"].each do |method|
      out = checked("lib/integer.rb" => "class Integer\n  #{method}\nend\n", "lib/use.rb" => LOCAL)
      refute_includes out, "lib/use.rb:3:", out
    end
  end

  def test_a_module_can_supply_the_integer_method
    ["include Enumerable", "prepend Enumerable", "send(:include, Enumerable)"].each do |mixer|
      out = checked("lib/integer.rb" => "class Integer\n  #{mixer}\n  alias each times\nend\n",
        "lib/use.rb" => LOCAL.sub("upcase", "sum"))
      refute_includes out, "lib/use.rb:3:", out
    end
  end

  def test_a_mixin_does_not_have_to_spell_the_class
    ["1.class", "NumberClass"].each do |receiver|
      out = checked("lib/name.rb" => "NumberClass = Integer\n",
        "lib/mix.rb" => "#{receiver}.include Enumerable\n#{receiver}.alias_method :each, :times\n",
        "lib/use.rb" => LOCAL.sub("upcase", "sum"))
      refute_includes out, "lib/use.rb:3:", out
    end
  end

  def test_the_application_can_replace_singleton_class
    setup = <<~'RUBY'
      class Box
        def singleton_class = Integer
      end
      Box.new.singleton_class.include Enumerable
      Integer.alias_method :each, :times
    RUBY
    out = checked("lib/mix.rb" => setup, "lib/use.rb" => LOCAL.sub("upcase", "sum"))
    refute_includes out, "lib/use.rb:3:", out
  end

  def test_a_string_can_supply_the_mixin
    %w[class_eval module_eval].each do |evaluator|
      out = checked("lib/mix.rb" => "class Integer; alias each times; end\nInteger.#{evaluator}('include Enumerable')\n",
        "lib/use.rb" => LOCAL.sub("upcase", "sum"))
      refute_includes out, "lib/use.rb:3:", out
    end
  end

  private

  def checked(files)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      Probe.write(root, "labels.gemspec", "Gem::Specification.new { |s| s.name = %(labels) }")
      Probe.write(root, "Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      Probe.write(root, "lib/control.rb", ":plain.no_such_method\n")
      files.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      status, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      assert_equal 1, status, out + err
      assert_includes out, "lib/control.rb:1:", out + err
      out
    end
  end
end
