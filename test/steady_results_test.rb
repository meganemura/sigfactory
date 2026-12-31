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

  def test_a_copy_can_read_another_slot_through_a_reader
    text = <<~'APP'
      class Crate
        def initialize
          @fruit = ["lime", nil].first
        end
        def source = @fruit
        def direct = @a ||= @fruit
        def grouped = (@b ||= @fruit)
        def implicit = @c ||= source
        def explicit = @d ||= self.source
        def bad = direct.upcase
        def use_source = source ? source.upcase : ""
        def use_direct = direct ? direct.upcase : ""
        def use_grouped = grouped ? grouped.upcase : ""
        def use_implicit = implicit ? implicit.upcase : ""
        def use_explicit = explicit ? explicit.upcase : ""
      end
    APP
    [text, text.sub('["lime", nil]', '[nil, "lime"]')].each do |source|
      run_on(source) do |marked, refused, output|
        assert_equal %w[direct explicit grouped implicit source], marked
        assert_equal ["bad"], refused, output
      end
    end
  end

  def test_a_memo_can_follow_other_repeatable_readers
    text = <<~'APP'
      class Crate
        attr_reader :fruit
        def initialize
          @fruit = ["lime", nil].first
          @backup = @fruit
          @flag = false
        end
        def source = @fruit
        def relay = source
        def direct = @a ||= source
        def generated = @b ||= fruit
        def chained = @c ||= relay
        def use_direct = direct ? direct.upcase : ""
        def use_generated = generated ? generated.upcase : ""
        def use_chained = chained ? chained.upcase : ""
        def saved = @saved ||= @fruit
        def twice = @d ||= saved
        def fallback = @fruit || nil
        def via_fallback = @e ||= fallback
        def tail = @f ||= [nil, @fruit].last
        def use_twice = twice ? twice.upcase : ""
        def use_fallback = via_fallback ? via_fallback.upcase : ""
        def use_tail = tail ? tail.upcase : ""
        def local
          value = @fruit
          value
        end
        def last_item = [nil, @fruit].last
        def indirect = @g ||= last_item
        def copied = @h ||= local
        def only = @i ||= [@fruit].sample
        def use_indirect = indirect ? indirect.upcase : ""
        def use_copied = copied ? copied.upcase : ""
        def use_only = only ? only.upcase : ""
        def optional(unused = nil) = @fruit
        def grouped
          begin
            @fruit
          end
        end
        def from_local
          item = @fruit
          @j ||= item
        end
        def from_default = @k ||= optional
        def from_group = @l ||= grouped
        def from_self = @m ||= (self).source
        def from_array = @n ||= ([@fruit]).sample
        def from_pair = @o ||= [@fruit, @fruit].sample
        def use_local = from_local ? from_local.upcase : ""
        def use_default = from_default ? from_default.upcase : ""
        def use_group = from_group ? from_group.upcase : ""
        def use_self = from_self ? from_self.upcase : ""
        def use_array = from_array ? from_array.upcase : ""
        def use_pair = from_pair ? from_pair.upcase : ""
        def counted
          @hits = 1
          @hits += 1
          @fruit
        end
        def supplied(value = (@hits += 1)) = @fruit
        def saved_value
          @tmp = @fruit
          @tmp
        end
        def with_count = @p ||= counted
        def with_argument = @q ||= supplied(1)
        def with_scratch = @r ||= saved_value
        def use_count = with_count ? with_count.upcase : ""
        def use_argument = with_argument ? with_argument.upcase : ""
        def use_scratch = with_scratch ? with_scratch.upcase : ""
        def guarded
          @tmp = @fruit
          @tmp ? @tmp : nil
        end
        def reset
          @hits = 1
          @hits += 1
          @hits = 0 if @hits > 10
          @fruit
        end
        def settled
          @stable ||= @fruit
          @stable ? @fruit : nil
        end
        def with_guard = @s ||= guarded
        def with_reset = @t ||= reset
        def use_guard = with_guard ? with_guard.upcase : ""
        def use_reset = with_reset ? with_reset.upcase : ""
        def use_settled = settled ? settled.upcase : ""
        def same
          @flag = !@flag
          @flag ? @fruit : @fruit
        end
        def same_memo = @u ||= same
        def same_relay = @v ||= same_memo
        def use_same = same_memo ? same_memo.upcase : ""
        def use_relay = same_relay ? same_relay.upcase : ""
        def cached
          fresh = @w.nil?
          @w ||= @fruit
          fresh ? @fruit : @backup
        end
        def use_cached = cached ? cached.upcase : ""
      end
    APP
    run_on(text) do |marked, refused, output|
      assert_empty refused, output
      assert_empty %w[direct generated chained twice via_fallback tail indirect copied only] - marked
    end
  end

  def test_a_memo_can_retry_after_nil_or_return_a_value_from_before_the_write
    text = <<~'APP'
      class Desk
        def initialize
          @flag = false
          @saved = [nil, "pear"].first
          @copy = [nil, "pear"].first
          @flip = nil
        end

        def pick
          @flag = !@flag
          @flag ? nil : "pear"
        end

        def changing
          @first ||= pick
          @first ? nil : "fresh"
        end

        def retrying
          @second ||= pick
        end

        def toggling
          @flip ||= @flip.nil? ? false : nil
          @flip.nil? ? nil : "fresh"
        end

        def previous
          old = @saved.nil?
          (@saved ||= "pear")
          old ? "fresh" : nil
        end

        def copied = @other ||= @copy

        def bad_change
          return "none" if changing.nil?
          changing.upcase
        end

        def pick_case
          @flag = !@flag
          case @flag
          when true then nil
          else "pear"
          end
        end
        def via_case = @fourth ||= pick_case
        def bad_case = via_case.nil? ? via_case.to_a : []
        def grouped = @third ||= (self).pick
        def bad_group
          return [] unless grouped.nil?
          grouped.to_a
        end

        def bad_retry
          return [] unless retrying.nil?
          retrying.to_a
        end

        def bad_toggle
          return "none" if toggling.nil?
          toggling.upcase
        end

        def bad_previous
          return "none" if previous.nil?
          previous.upcase
        end

        def good = copied ? copied.upcase : ""
      end
    APP
    desk = Module.new.tap { _1.module_eval(text) }.const_get(:Desk)
    failures = %w[bad_case bad_change bad_group bad_previous bad_retry bad_toggle]
    failures.each { |name| assert_raises(NoMethodError) { desk.new.public_send(name) } }
    assert_equal "", desk.new.good
    run_on(text) do |marked, refused, output|
      assert_equal failures, refused, output
      assert_includes marked, "copied"
      assert_empty marked & %w[changing previous retrying toggling]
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
    forms = { "text" => ["to_s", "\"\#{self}\""], "interned" => ["to_s", ":\"\#{self}\""], "written" => ["to_s", "format(\"%s\", self)"], "name" => ["to_s", "one = self\n\"\#{one}\""],
              "parts" => ["to_ary", "a, b = self"], "splat" => ["to_a", "[*self]"], "unequal" => ["==(o)", "self != 1"], "asked" => ["===(o)", "case 1\nwhen self then 1\nend"],
              "pattern" => ["deconstruct", "case self\nin [x] then 1\nend"], "keys" => ["deconstruct_keys(_)", "self => { a: }"], "key" => ["hash", "{ self => 1 }"] }
    [["clear.to_s", forms.keys.sort], ["1.to_s", []], ["(@seen ||= 1).to_s", []]].each do |body, told|
      text = forms.map do |name, (asked, code)|
        "class #{name.capitalize}\n  attr_reader :note\n  def set = @note = \"abc\"\n  def clear = @note = nil\n  def #{asked} = #{body}\n  def #{name}\n    return \"\" unless note\n    #{code}\n    note.upcase\n  end\nend\n"
      end.join
      run_on(text) { |_, _, output| assert_equal told, output.lines.grep(/can be nil here/).map { |line| text.lines.first(line[/:(\d+):/, 1].to_i).join.scan(/def (\w+)$/).flatten.last }.sort, output }
    end
  end

  # Ruby calls some methods with no call in the text. Such a place counts only
  # where the project's own method of that name changes something: most texts
  # hold one that does not, as the to_s of this desk.
  def test_a_method_that_ruby_calls_itself_and_that_changes_something_is_refused
    text = <<~'APP'
      class Desk
        attr_reader :note

        def initialize(size) = @note = ("a b" if size > 1)
        def drop = @note = nil
        def to_s = "desk #{note}"
        def to_ary = [drop, 1]
        def to_a = [drop]
        def to_str = drop.to_s
        def ===(other) = other.nil? && drop.nil?
        def self.===(desk) = desk.drop.nil?
        def deconstruct_keys(_) = { size: drop }
        def exception(*) = StandardError.new(drop.to_s)

        def bad_pair
          return "" unless note

          a, b = self
          note.upcase
        end

        def bad_splat
          return "" unless note

          [*self]
          note.upcase
        end

        def bad_join
          return "" unless note

          "a" + self
          note.upcase
        end

        def bad_when
          return "" unless note

          case 1
          when self then 1
          end
          note.upcase
        end

        def bad_class
          return "" unless note

          case self
          when self.class then 1
          end
          note.upcase
        end

        def bad_pattern
          return "" unless note

          self => { size: }
          note.upcase
        end

        def bad_raise
          return "" unless note

          begin
            raise self
          rescue StandardError
            note.upcase
          end
        end

        def ok_text
          return "" unless note

          "#{self}"
          note.upcase
        end

        def ok_format
          return "" unless note

          "#{note} #{1 + 1}"
          a, b = [1, 2]
          case a
          when 1, String then b
          end
          note.upcase
        end
      end
    APP
    run_on(text) { |_, refused, output| assert_equal %w[bad_class bad_join bad_pair bad_pattern bad_raise bad_splat bad_when], refused, output }
  end

  def test_a_to_s_that_changes_something_is_refused_in_a_text
    text = <<~'APP'
      class Desk
        attr_reader :note

        def initialize(size) = @note = ("a b" if size > 1)
        def drop = @note = nil
        def to_s = drop.to_s

        def bad_text
          return "" unless note

          "#{self}"
          note.upcase
        end

        def bad_format
          return "" unless note

          format("%s", self)
          note.upcase
        end

        def bad_different
          desk = Desk.new(2)
          return "" unless desk.note

          print(desk)
          desk.note.upcase
        end

        def ok_text
          return "" unless note

          "#{1 + 1} #{"a".upcase}"
          note.upcase
        end
      end
    APP
    run_on(text) do |_, refused, output|
      assert_equal %w[bad_different bad_format bad_text], refused, output
      assert_includes output, "It was checked on line 9, but to_s, which Ruby calls for `\#{self}`, on line 11 can change it."
    end
  end

  # A call between the two counts where the project's own methods show that it
  # writes what the reader reads, whatever way it goes, and no other does.
  def test_only_a_call_that_writes_what_the_reader_reads_is_refused
    text = <<~'APP'
      class Desk
        attr_reader :note

        def initialize(size)
          @note = ("a b" if size > 1)
          @name = "a b"
          @out = $stdout
        end

        def last = @name.split.first
        def lines = @name
        def log(text) = @out.puts("[#{Time.now}] #{text}")
        def heading(text, level) = "#{"#" * level} #{text.to_s.strip}"
        def add(line) = @name.replace("b")
        def check! = (raise ArgumentError if @name.empty?)
        def lock = @lock ||= Mutex.new
        def collect(out) = out << 1
        def drop = @note = nil
        def far = heading(near, 1)
        def near = (drop; 1)
        def swap(desk) = desk.drop
        def cut(list) = list.clear
        alias toss drop

        def ok_helpers
          return "" unless note

          log("x")
          title = heading("x", 2)
          add("x")
          check!
          collect([])
          Shelf.new(2).items.each { |item| log(item) }
          note.upcase + title
        end

        def ok_block
          return "" unless note

          lock.synchronize { note.upcase }
        end

        def ok_new
          return "" unless note

          File.write("x", note)
          shelf = Shelf.new(1)
          shelf.fill
          note.upcase
        end

        def ok_other_list
          return "" unless last

          cut(+"b")
          last.upcase
        end

        def bad_add
          return "" unless last

          add("x")
          last.upcase
        end

        def bad_far
          return "" unless note

          far
          note.upcase
        end

        def bad_alias
          return "" unless note

          toss
          note.upcase
        end

        def bad_argument
          return "" unless note

          swap(self)
          note.upcase
        end

        def bad_send
          return "" unless note

          send(:drop)
          note.upcase
        end

        def bad_list
          return "" unless last

          cut(@name)
          last.upcase
        end

        def bad_reader
          return "" unless last

          lines.clear
          last.upcase
        end

        def bad_local
          held = @name
          return "" unless last

          held.clear
          last.upcase
        end

        def bad_inspect
          return "" unless note

          [self].inspect
          note.upcase
        end

        def inspect = drop.to_s
      end

      class Shelf
        attr_reader :items

        def initialize(count) = @items = Array.new(count) { "a" }
        def fill = @items.push("b")
      end
    APP
    run_on(text) do |_, refused, output|
      assert_equal %w[bad_add bad_alias bad_argument bad_far bad_inspect bad_list bad_local bad_reader bad_send], refused, output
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
