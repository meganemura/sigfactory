# frozen_string_literal: true

require "test_helper"
require "active_support/core_ext/array/access"
require "sigfactory/names/renamed"

# Array#prepend and String#prepend have the name of the call that mixes a
# module in. Ruby is the judge: each line of ADDS mixes nothing in, whatever
# the class and the module are, and each of MIXES does.
class ListPrependsTest < Minitest::Test
  # item is a module, in the worst case, and home a class.
  ADDS = <<~'RUBY'
    [home].to_a.prepend(item)
    [home].to_a.excluding(item).prepend(item).compact
    [home, item].prepend(item)
    ["a"].map(&:to_s).prepend(item)
    ("a".split(",")).prepend(item)
    names = [home]; names.prepend(item)
    names = [home].compact; names = names.uniq; names.prepend(item)
    names = []; [1].each { names.prepend(item) }
    home.prepend(item, partial: "orders/order")
    [1].map { next home }.prepend(item)
    home.prepend("orders", item)
    home.prepend(item, :orders)
    +"a".prepend(item)
  RUBY

  MIXES = <<~'RUBY'
    home.prepend(item)
    [home].first.prepend(item)
    names = home; names.prepend(item)
    names = [home]; names = names.first; names.prepend(item)
    names, = [home, 1]; names.prepend(item)
    names = [home]; names.each { |names| names.prepend(item) }
    names = [home]; binding.local_variable_set(:names, home); names.prepend(item)
    (home).prepend(item)
    home.itself.prepend(item)
    [1].map { break home }.prepend(item)
    [2, 1].sort_by { |each| break home if each }.prepend(item)
    names = [1].collect { break home }; names.prepend(item)
    home.prepend(item, item)
    home.then { _1.prepend(item) }
    home.freeze.prepend(item) rescue Class.new.prepend(item)
  RUBY

  def plain(text, *others)
    files = { "a.rb" => "def go(home, item)\n  #{text}\nend\n", **others.each_with_index.to_h { |other, at| ["#{at}.rb", other] } }
    Sigfactory::Renamed.new(files).plain(files).fetch("a.rb").lines[1].strip
  end

  def test_an_addition_to_a_list_reads_as_another_word
    ADDS.lines(chomp: true).each { |line| refute_includes plain(line), "prepend", line }
    MIXES.lines(chomp: true).each { |line| assert_equal line, plain(line) }
  end

  def test_ruby_mixes_nothing_in_by_a_line_that_reads_so
    { ADDS => false, MIXES => true }.each do |lines, mixes|
      lines.lines(chomp: true).each do |line|
        made = []
        item = Module.new { define_singleton_method(:prepended) { |base| made << base } }
        begin
          Class.new { class_eval "def go(home, item)\n  #{line}\nend", __FILE__, __LINE__ }.new.go(Class.new, item)
        rescue TypeError
          nil
        end
        assert_equal mixes, made.any?, line
      end
    end
  end

  # Where the app says what a method of the name gives, a receiver says
  # nothing.
  def test_a_name_that_the_app_may_define_keeps_the_call
    line = "home.excluding(1).prepend(item)"
    refute_equal line, plain(line)
    refute_equal line, plain(line, "orders.each(&:excluding)\nputs excluding\n")
    ["def excluding(*) = Order\n", "def self.excluding(*) = Order\n", "class Order\n  class << self\n    attr_reader :size, :excluding\n  end\nend\n", "alias excluding itself\n",
     "alias_method \"excluding\", :itself\n", "%i[size excluding].each { |name| define_method(name) { Order } }\n", "def prepend(*) = super\n", "alias_method :prepend, :include\n",
     "class Mixer < SimpleDelegator\n  def method_missing(name, *given) = super(name, *given.map { |each| Object.const_get(each) })\nend\n"].each do |other|
      assert_equal line, plain(line, other), other
    end
  end

  # A reader finds a call of the checker by its line and its name.
  def test_a_call_of_the_checker_gets_the_name_that_the_text_has
    text = "[1].prepend(item)\nhome.prepend(item)\n[1].prepend(item); home.prepend(item)\n[1]\n  .prepend(item)\n"
    renamed = Sigfactory::Renamed.new({ "a.rb" => text })
    read = renamed.plain({ "a.rb" => text }).fetch("a.rb")
    assert_equal %w[unshift prepend prepend prepend], read.scan(/unshift|prepend/).first(4)
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "prepend", kind: "typed", receiver: nil, receiver_type: "::Array[::Integer]", reached: [], arguments: [], keywords: {}, spread: nil, placed: nil, gives: nil)
    names = renamed.called([call, *[2, 3, 4, 5].map { call.with(line: _1) }, call.with(name: "first"), call.with(path: "b.rb")]).map(&:name)
    assert_equal %w[unshift prepend prepend unshift unshift first prepend], names
    # String has no unshift for a checker that reads the text.
    assert_equal text, renamed.plain({ "a.rb" => text }, lists: false).fetch("a.rb")
  end

  def test_no_place_moves
    text = "def go(item)\n  # é\n  é = [\"é\"].to_a.prepend(item).size; é\nend\n"
    read = Sigfactory::Renamed.new({ "a.rb" => text }).plain({ "a.rb" => text }).fetch("a.rb")
    assert_equal text.sub("prepend", "unshift"), read
    assert_equal text.encoding, read.encoding
  end

  # What it is for: the app's own def keeps its place.
  def test_the_def_of_another_class_stays_closed
    box = "class Box\n  def x = 1\nend\n"
    open = ->(text) { files = { "box.rb" => box, "a.rb" => text }; Sigfactory::Redefined.places(Sigfactory::Renamed.new(files).plain(files)).key?(["box.rb", 2]) }
    refute open.("def go(rows, first) = rows.to_a.prepend(first)\n")
    refute open.("def go(first) = turbo_stream.prepend(first, partial: \"orders/order\")\n")
    assert open.("def go(rows, first) = rows.prepend(first)\n")
    # Ruby hands on no hash here.
    ["**{}", "**none"].each { |empty| assert open.("def go(rows, none = {}) = rows.prepend(Late, #{empty})\n"), empty }
  end
end
