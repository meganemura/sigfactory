# frozen_string_literal: true

require "test_helper"

# Which results that can be nil give the same value twice, so a caller may
# test one and call it again. The whole command runs: the mark, the reads that
# the checker then allows, and the ones where a change comes between.
class SteadyResultsTest < Minitest::Test
  # Writes the class with one caller per way, and gives the methods marked pure
  # and the lines of the callers refused.
  def run_on(text)
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib"), File.join(root, "config")])
      File.write(File.join(root, "lib/desk.rb"), text)
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      %w[init rbs].each do |command|
        status, _, err = Shop.sigfactory(root, command)
        assert_equal 0, status, err
      end
      marked = Dir[File.join(root, "sig/sigfactory/**/*.rbs")].flat_map { File.read(_1).scan(/%a\{pure\} (?:private )?def (\w+[?!]?):/) }.flatten.sort
      _, output, = Shop.sigfactory(root, "check", "--no-baseline")
      refused = output.scan(/^lib\/desk\.rb:(\d+):/).flatten.map { |line| text.lines.first(line.to_i).join.scan(/def (\w+)/).flatten.last }.uniq
      yield marked, refused.sort, output
    end
  end

  def test_a_body_that_only_reads_is_marked_and_no_other
    text = <<~'APP'
      class Desk
        attr_reader :note

        def initialize(size)
          @note = "a b".split.first if size > 1
          @name = "a b"
          @words = ["a"]
        end

        def first = @name.split.first
        def memo = @memo ||= "a b".split.first
        def through = first
        def found = %w[a b].find { |word| word.size == 1 }
        def branch = (note if first)
        def odd = [1, 2].shuffle.first
        def random = ("a" if rand > 0.5)
        def taken = "a b".split.shift
        def held = @words.first
        def given(size) = ("a" if size > 1)
        def reset = (@note = nil if first; @note)
        def ok_note = note ? note.upcase : ""
        def ok_first = first ? first.upcase : ""
        def ok_memo = memo ? memo.upcase : ""
        def ok_through = through ? through.upcase : ""
        def ok_hidden = hidden ? hidden.upcase : ""

        private

        def hidden = note
      end

      Desk.new(2)
    APP
    run_on(text) do |marked, refused, output|
      assert_equal %w[branch first found held hidden memo note through], marked
      assert_empty refused, output
    end
  end

  # The mark lets the checker keep the test, so each change is ours to name,
  # and what sigfactory cannot read counts as one.
  def test_a_change_between_the_test_and_the_call_is_refused
    text = <<~'APP'
      class Desk
        attr_reader :note

        def initialize(size)
          @note = "a b".split.first if size > 1
          @name = "a b"
        end

        def first = @name.split.first
        def memo = @memo ||= "a b".split.first
        def through = first
        def drop = @note = nil
        def wipe = @name.clear
        def forget = @memo = nil

        def bad_call
          return "" unless note

          drop
          note.upcase
        end

        def bad_inside
          return "" unless first

          wipe
          first.upcase
        end

        def bad_text
          return "" unless first

          @name.clear
          first.upcase
        end

        def bad_memo
          return "" unless memo

          forget
          memo.upcase
        end

        def bad_through
          return "" unless through

          @name = ""
          through.upcase
        end

        def bad_write
          return "" unless note

          @note = nil
          note.upcase
        end

        def bad_case
          case note
          when String
            drop
            note.upcase
          end
        end

        def bad_loop
          return unless note

          2.times do
            note.upcase
            drop
          end
        end

        def bad_handed(other)
          return "" unless note

          other.take(self)
          note.upcase
        end

        def ok_between
          return "" unless note

          count = [1, 2].size
          puts first
          note.upcase + count.to_s
        end

        def bad_passed
          return "" unless note

          drop
          shown(note)
        end

        def ok_passed
          return "" unless note

          Other.count
          shown(note)
        end

        def shown(text) = text.upcase

        def ok_again
          return "" unless note

          drop
          return "" unless note

          note.upcase
        end

        def bad_other
          desk = Desk.new(2)
          return "" unless desk.first

          desk.wipe
          desk.first.upcase
        end
      end

      class Other
        def self.count = [1].sum
      end
    APP
    run_on(text) do |marked, refused, output|
      assert_equal %w[first memo note through], marked
      assert_equal %w[bad_call bad_case bad_handed bad_inside bad_loop bad_memo bad_other bad_passed bad_text bad_through bad_write], refused, output
    end
  end

  # Ruby calls to_s, to_ary, ==, and others where the text names no method. One
  # that writes is a change, and one that only reads is none.
  def test_a_method_that_ruby_calls_by_itself_is_a_change_where_it_writes
    forms = { "text" => ["to_s", "\"\#{self}\""], "symbol" => ["to_s", ":\"\#{self}\""], "written" => ["to_s", "format(\"%s\", self)"], "name" => ["to_s", "one = self\n\"\#{one}\""],
              "parts" => ["to_ary", "a, b = self"], "splat" => ["to_a", "[*self]"], "unequal" => ["==(o)", "self != 1"], "asked" => ["===(o)", "case 1\nwhen self then 1\nend"],
              "pattern" => ["deconstruct", "case self\nin [x] then 1\nend"], "keys" => ["deconstruct_keys(_)", "self => { a: }"], "key" => ["hash", "{ self => 1 }"] }
    [["clear.to_s", forms.keys.sort], ["1.to_s", []], ["(@seen ||= 1).to_s", []]].each do |body, told|
      text = forms.map do |name, (asked, code)|
        "class #{name.capitalize}\n  attr_reader :note\n  def set = @note = \"abc\"\n  def clear = @note = nil\n  def #{asked} = #{body}\n  def #{name}\n    return \"\" unless note\n    #{code}\n    note.upcase\n  end\nend\n"
      end.join
      run_on(text) { |_, _, output| assert_equal told, output.lines.grep(/can be nil here/).map { |line| text.lines.first(line[/:(\d+):/, 1].to_i).join.scan(/def (\w+)$/).flatten.last }.sort, output }
    end
  end

  # An object of the class may be one of the subclass, whose method answers.
  def test_an_override_that_changes_takes_the_mark_away
    text = <<~'APP'
      class Desk
        def note = "a b".split.first
      end

      class Drawer < Desk
        def note = ("a" if rand > 0.5)
      end
    APP
    run_on(text) { |marked, _, _| assert_empty marked }
  end
end
