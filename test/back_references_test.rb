# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/checker/back_references"

# Steep raises on a read of "$&" and leaves the whole file unchecked, so the
# checker reads `$1` in its place.
class BackReferencesTest < Minitest::Test
  include Hegel::Syntax::Methods

  READS = %w[$& $` $' $+].freeze
  # Lines that read the variable at %s, and lines that only spell it.
  READING = ["%s", "x = %s || y", "line.gsub(/é/) { %s }", "\"é\#%s1\"", "\"a \#{%s} b\"", "return \"\" unless %s", "defined?(%s)", "[%s, $1, $~]", "%%w[a].each { |a| a == %s }"].freeze
  SPELLING = ["# %s", "'é%s'.size", "%%q(%s)", "alias $LAST %s", "/a%s/ if x"].freeze

  def test_each_read_becomes_the_first_group_and_nothing_moves
    Hegel.test(test_cases: 100, seed: 2161) do |tc|
      read = tc.draw(sampled_from(READS))
      forms = tc.draw(arrays(sampled_from(READING + SPELLING), min_size: 1, max_size: 5))
      text = "#{forms.map { format(_1, read) }.join("\n")}\n"
      next unless Prism.parse(text).success?

      expected = "#{forms.map { format(_1, READING.include?(_1) ? "$1" : read) }.join("\n")}\n"
      assert_equal expected, Sigfactory::BackReferences.numbered(text)
    end
  end

  def test_a_text_that_does_not_parse_stays
    assert_equal "def one = $&)", Sigfactory::BackReferences.numbered("def one = $&)")
  end

  # The checker reads the file, and what is wrong on such a line is still
  # refused, a test of the variable or not.
  def test_the_file_is_checked
    ruby = <<~'RUBY'
      class Slip
        NAMES = {"a" => "Ann"}.freeze
        def names(line) = line.gsub(/(\w)/) { NAMES[$1] || $& }
        def short(line)
          line =~ /\w/
          $&.length
          $1 && $&.length
          $& && $&.pred
          line.lenght
        end
      end
    RUBY
    rbs = "class Slip\n  NAMES: Hash[String, String]\n  def names: (String) -> String\n  def short: (String) -> untyped\nend\n"
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "sig")])
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      File.write(File.join(dir, "lib/slip.rb"), ruby)
      File.write(File.join(dir, "sig/slip.rbs"), rbs)
      found = Sigfactory::Project.open(dir).diagnostics(["lib/slip.rb"]).map { [_1.first.line, _1.first.message] }
      assert_equal [
        [6, "Type `(::String | nil)` does not have method `length`"],
        [7, "Type `(::String | nil)` does not have method `length`"],
        [8, "Type `(::String | nil)` does not have method `pred`"],
        [9, "Type `::String` does not have method `lenght`"]
      ], found
    end
  end
end
