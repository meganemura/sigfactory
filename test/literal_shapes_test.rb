# frozen_string_literal: true

require "test_helper"
require "securerandom"

# What the literal a method of Ruby is called with says of the elements it
# gives. Each line of RUNS runs in Ruby, and each of
# REFUSED raises there or stands for a mistake.
class LiteralShapesTest < Minitest::Test
  RUNS = <<~'RUBY'
    [([65].respond_to?(:unpack1) or return "A".unpack1("H*")), [65].unpack1("H*")]
    [[([65].respond_to?(:unpack1) or return "A".unpack1("H*"))].unpack1("H*")]
    [-> { "A".unpack1("H*") }, -> { [65].unpack1("H*") }].first.call
    (result = [65].respond_to?(:unpack1) ? [] : nil; [result&.push([65].unpack1("H*")), "A".unpack1("H*")])
    (return "41" unless [65].respond_to?(:unpack1); ["A".unpack1("H*"), [65].unpack1("H*")])
    [65].respond_to?(:unpack1) ? [65].unpack1("H*") : [65].pack("C*").unpack1("H*")
    (begin; [65].unpack1("H*"); rescue NoMethodError; "A".unpack1("H*"); end)
    (x = 2; 1.times { x = "a" }; ["x".unpack1("m"), x.unpack1("m")])
    ["x".unpack1("m"), (true ? "a" : 2).unpack1("m")]
    ["x".unpack1("m"), "x"[0].unpack1("m")]
    ["x"[0].unpack1("m"), "x".unpack1("m")]
    ["x".unpack1("m"), ("a" if true).unpack1("m")]
    ENV["MISSING_SHELLS"]&.unpack1("H*")&.upcase
    "YQ=="&.unpack1("m").upcase
    "YQ==".unpack1("m").unpack1("H*").upcase
    (s = "YQ==".unpack1("m")) && s.unpack1("H*").upcase
    "YQ==".unpack1("m").then { |s| s.unpack1("H*").upcase }
    ["YQ==".unpack1("m").upcase, "Yg==".unpack1("m").upcase]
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
    ["x".unpack1("m"), [1].first.unpack1("m"), 1.unpack1("m").first]
    ["abc".unpack1("m"), "a".unpack1("m") { 2 }.upcase]
    ["abc".unpack1("m").upcase, (nil)&.unpack1("m")]
    (v = nil; ["abc".unpack1("m").upcase, v&.unpack1("m")])
    ["using".unpack1("H*"), false.unpack1("H*")]
    ["abc".unpack1("H*"), [].unpack1("m")]
    ["abc".unpack1("H*").upcase, 1&.unpack1("m")]
    [1&.unpack1("m"), "abc".unpack1("H*").upcase]
    ["abc"&.unpack1("H*").upcase, nil&.unpack1("m")]
    ["abc".unpack1("H*").upcase, "a"&.unpack1("H*") { |x| x }]
    ENV["MISSING_SHELLS"]&.unpack1("H*").upcase
    ["YQ==".unpack1("m"), 1&.unpack1("m")]
    ["YQ==".unpack1("m"), 1.unpack1("m")]
    [1.unpack1("m"), "YQ==".unpack1("m")]
    ["雪".unpack1("H*").upcase, 1.unpack1("m")]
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
      Probe.write(root, "lib/derived.rb", <<~'SOURCE')
        class Derived < ([].respond_to?(:unpack1) or return; Object)
          def decode = ["A".unpack1("H*"), [].unpack1("H*")]
        end
      SOURCE
      Probe.write(root, "lib/native.rb", <<~'SOURCE')
        return unless [65].respond_to?(:unpack1)
        class Native
          def decode = ["A".unpack1("H*"), [65].unpack1("H*")]
        end
      SOURCE
      Probe.write(root, "lib/tag.rb", <<~'SOURCE')
        class TagCases
          def earlier = ["A".unpack1("H*"), [1].first.unpack1("H*"), [].unpack1("H*")]
          def strict = ["!".unpack1("m0"), [].unpack1("H*")]
          def huge = ["x".unpack1("H9999999999999999999999999"), [].unpack1("H*")]
          def nested = [["!".unpack1("m0")].unpack1("H*"), [].unpack1("H*")]
          def optional(flag = ([65].respond_to?(:unpack1) or throw :fallback, "41")) = ["A".unpack1("H*"), [65].unpack1("H*")]
          def fallback(value)
            throw :fallback, value unless [65].respond_to?(:unpack1)
            value
          end
          def pair = [fallback("A".unpack1("H*")), [65].unpack1("H*")]
          def via_block = [yield("A".unpack1("H*")), [65].unpack1("H*")]
          def direct = [([65].respond_to?(:unpack1) or throw :fallback, "A".unpack1("H*")), [65].unpack1("H*")]
          if [65].respond_to?(:unpack1)
            def decode = ["A".unpack1("H*"), [65].unpack1("H*")]
          end
        end
        class Tag < String; end
        def tagged
          # @type var text: Object
          text = "x"
          ["x".unpack1("m"), text.unpack1("m"), (Tag.new("a") if true).unpack1("m")]
        end
      SOURCE
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      assert_empty out.lines.grep(%r{\Alib/(native|derived)\.rb}).grep(/unpack1/), out
      assert_empty out.lines.grep(%r{\Alib/tag\.rb}).reject { _1.include?("Method `::TagCases#decode` is not declared") }, out
      refused = out.lines.grep(%r{\Alib/labels\.rb}).map { _1[/:(\d+):/, 1].to_i - 2 }.uniq
      assert_equal (RUNS.lines.size...lines.size).to_a, refused, out
      REFUSED.lines.each_with_index do |line, at|
        number = RUNS.lines.size + at + 2
        if line.include?("unpack1")
          findings = out.lines.grep(%r{\Alib/labels\.rb:#{number}:})
          if line.include?("[1].first")
            assert_equal 2, findings.size, out
            next
          end
          assert_equal 1, findings.size, out
        end
        source = "  def m#{number - 2} = (#{line}"
        next unless (match = /(?:1&?\.(unpack1)|(nil)&\.unpack1)/.match(source))

        column = match.begin(1) || match.begin(2)
        assert_equal [column], out.lines.grep(%r{\Alib/labels\.rb:#{number}:}).map { _1.split(":")[2].to_i }, out
      end
    end
  end

  def test_a_hash_key_can_leave_before_the_call
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      Probe.write(root, "labels.gemspec", "Gem::Specification.new { |s| s.name = %(labels) }")
      Probe.write(root, "Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      Probe.write(root, "lib/labels.rb", <<~'SOURCE')
        class Labels
          def pair = [{[] => "A".unpack1("H*")}, [].unpack1("H*")]
          def read = ["A".unpack1("H*"), {[] => 1}.unpack1("H*")]
          def reverse = [[].unpack1("H*"), {[] => "A".unpack1("H*")}]
          def decode = catch(:fallback) { pair }
          def count = [["A".unpack1("H*")].first([]), [].unpack1("H*")]
        end
        class Array
          def to_int
            throw :fallback, "41" if empty?
            1
          end
          def hash
            throw :fallback, "41" if empty?
            super
          end
        end
      SOURCE
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      assert_equal [4], out.lines.grep(%r{^lib/labels\.rb:.*does not have method .unpack1}).map { _1.split(":")[1].to_i }, out
    end
  end

  def test_class_loading_uses_decoded_names
    ['Object.public_send("auto\x6coad", :Native, "gate")',
     'Object.send(:"auto\x6coad", :Native, "gate")',
     'Object.method("auto\x6coad").call(:Native, "gate")'].each do |text|
      assert Sigfactory::LiteralShapes.loading_hook?(Prism.parse(text).value)
    end
    refute Sigfactory::LiteralShapes.loading_hook?(Prism.parse("# eval").value)
  end

  def test_class_loading_can_stop_before_the_body
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      Probe.write(root, "labels.gemspec", "Gem::Specification.new { |s| s.name = %(labels) }")
      Probe.write(root, "Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      Probe.write(root, "lib/labels.rb", <<~'SOURCE')
        class Native
          def decode = ["A".unpack1("H*"), [].unpack1("H*")]
          def control = :x.unpack1("m")
        end
      SOURCE
      Probe.write(root, "lib/hooks.rb", 'autoload :Native, File.expand_path("gate.rb", __dir__)')
      Probe.write(root, "lib/gate.rb", 'throw :fallback unless [].respond_to?(:unpack1)')
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      refute_match(%r{^lib/labels\.rb:2:}, out)
      assert_match(%r{^lib/labels\.rb:3:}, out)
      Probe.write(root, "lib/hooks.rb", <<~'SOURCE')
        def Object.const_added(name)
          throw :fallback if name == :Native && ![].respond_to?(:unpack1)
        end
      SOURCE
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      refute_match(%r{^lib/labels\.rb:2:}, out)
      assert_match(%r{^lib/labels\.rb:3:}, out)
    end
  end

  def test_unpacked_text_when_dispatch_is_custom
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      Probe.write(root, "labels.gemspec", "Gem::Specification.new { |s| s.name = %(labels) }")
      Probe.write(root, "Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      Probe.write(root, "lib/labels.rb", <<~'SOURCE')
        class Array
          def method_missing(name, *args)
            return pack("C*").public_send(name, *args) if name == :unpack1
            super
          end
        end
        class Labels
          def labels = ["x".unpack1("H*"), [65].unpack1("H*")]
          def control = 1.unpack1("m")
        end
      SOURCE
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      refute_match(%r{^lib/labels\.rb:8:}, out)
      assert_match(%r{^lib/labels\.rb:9:}, out)
    end
  end

  def test_a_computed_method_in_another_file_can_supply_unpack1
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      Probe.write(root, "labels.gemspec", "Gem::Specification.new { |s| s.name = %(labels) }")
      Probe.write(root, "Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      Probe.write(root, "lib/labels.rb", <<~'SOURCE')
        class Labels
          def labels = ["x".unpack1("m"), 1.unpack1("m")]
          def control = :x.unpack1("m")
        end
      SOURCE
      Probe.write(root, "lib/extension.rb", 'Integer.define_method("unpack" + "1") { |_| "ok" }')
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      refute_match(%r{^lib/labels\.rb:2:}, out)
      assert_match(%r{^lib/labels\.rb:3:}, out)
    end
  end

  def test_each_line_that_is_let_through_runs
    # CSV is no part of a plain Ruby 4.0.
    RUNS.lines.grep_v(/CSV/).each { |line| eval(line) } # rubocop:disable Security/Eval, Style/EvalWithLocation
  end
end
