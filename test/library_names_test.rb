# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/library_names"

# Which methods of the app a library's text may run with what it passes.
class LibraryNamesTest < Minitest::Test
  PAIR = [%w[req verifier], %w[req challenge]].freeze
  ONE = [%w[req key]].freeze
  KEYED = [%w[req key], %w[keyreq by], %w[key limit]].freeze
  ANY = [["rest", "all"]].freeze

  def runs(text, parameters, kind: ".rb") = Sigfactory::LibraryNames.in(text, kind, { "fetch!" => [parameters] })
  def assert_runs(text, parameters, **) = assert_equal({ ["fetch!", parameters] => 1 }, runs(text, parameters, **), text)
  def refute_runs(text, parameters, **) = assert_empty(runs(text, parameters, **), text)

  def test_a_word_that_is_no_call_runs_nothing
    ["# calls fetch! with a key", "def fetch!(key) = key", "fetching = refetch!(1)", "x.respond_to?(:fetch!)", "raise \"could not fetch! it: no key\""].each { refute_runs(_1, ONE) }
  end

  # Ruby raises on any other call before the body starts.
  def test_a_call_counts_where_the_method_takes_what_it_passes
    ["x.fetch!(1)", "fetch!(1)", "self.fetch! 1", "x&.fetch!(1)", "Box.fetch!(1)", "x.fetch!(by: 1)", "x.fetch!(*all)", "def go(...) = fetch!(...)"].each { assert_runs(_1, ONE) }
    ["x.fetch!", "x.fetch!(1, 2)", "x.fetch! { 1 }", "x.fetch!(1, by: 2)"].each { refute_runs(_1, ONE) }
    ["x.fetch!(1, by: 2)", "x.fetch!(1, by: 2, limit: 3)", "x.fetch!(1, **all)", "x.fetch!(*all)", "x.fetch!(1, key => 2)"].each { assert_runs(_1, KEYED) }
    ["x.fetch!(1)", "x.fetch!(by: 2)", "x.fetch!(1, limit: 3)", "x.fetch!(1, by: 2, page: 3)", "x.fetch!(1, 2, by: 2)"].each { refute_runs(_1, KEYED) }
    ["x.fetch!", "x.fetch! ||= 1", "x.fetch!(1, 2, 3)"].each { assert_runs(_1, ANY) }
  end

  # A name that some code holds may be sent with anything.
  def test_a_name_that_stands_as_a_value
    ["go(:fetch!)", "%w[fetch!]", "x.send(:fetch!, 1, 2)", "x.public_send(\"fetch!\", *all)", "alias go fetch!", "alias_method :go, :fetch!", "{ fetch!: 1 }", "x.each_entry(&:fetch!)", "x.method(:fetch!)"].each { assert_runs(_1, PAIR) }
    ["x.send(:fetch!, 1)", "x.try(:fetch!)", "all.reject(&:fetch!)", "all.inject(&:fetch!)"].each { refute_runs(_1, PAIR) }
    ["all.each_with_index(&:fetch!)", "x.try(:fetch!, 1)"].each { assert_runs(_1, ONE) }
  end

  # The app may put its method behind the library's.
  def test_a_super_in_a_method_of_the_name
    ["def fetch!(key) = super", "def self.fetch!(key) = super(key, 1)", "def fetch!(key) = go { super() }"].each { assert_runs(_1, PAIR) }
    refute_runs("def fetch!(key)\n  def other = super\nend", PAIR)
  end

  def test_code_in_a_string
    ["x.class_eval \"fetch!(a, b)\"", "CODE = \"x.fetch!(a, b)\"", "code << \"  value = x.fetch!(\"", "code << \"end; fetch!(\""].each { assert_runs(_1, PAIR) }
    ["CODE = \"x.fetch!(a)\"", "x.class_eval \"def fetch!(a) = a\"", "puts \"end of fetch! - \""].each { refute_runs(_1, PAIR) }
  end

  # Code in a string stands where the string starts.
  def test_the_line_is_the_first
    assert_equal({ ["fetch!", ONE] => 3 }, runs("# fetch!\nx\nx.fetch!(1)\nx.fetch!(2)\n", ONE))
    assert_equal({ ["fetch!", ONE] => 1 }, runs("x = <<~CODE\n  a.fetch!(\nCODE\n", ONE))
  end

  # A text that is no Ruby counts for each word of its code.
  def test_a_text_that_is_not_read
    assert_runs("fetch! it", PAIR, kind: ".haml")
    assert_runs("class <%= name %>\n  fetch!\nend".tr("\n", " "), PAIR)
    assert_equal({ ["fetch!", PAIR] => 3 }, runs("<p>fetch!</p>\n<%# x %>\n<% if x.fetch! %><%% fetch! %>", PAIR, kind: ".erb"))
    refute_runs("<p>fetch!</p><%= x %> fetch! <%% fetch! %>", PAIR, kind: ".erb")
  end

  # A linker keeps `fetch!` once where a file also holds `refetch!`.
  def test_a_compiled_file
    ["\0fetch!\0".b, "\x01refetch!\0\xFF".b, "RUST_BACKTRACE\0prefetch!size".b].each { |text| assert_equal({ ["fetch!", PAIR] => 0 }, runs(text, PAIR, kind: ".so"), text) }
    ["could not fetch! it\0".b, "fetch!ing\0".b, "fetch\0".b].each { |text| refute_runs(text, PAIR, kind: ".so") }
  end

  # Each method of the name is asked apart.
  def test_two_methods_of_a_name
    assert_equal({ ["fetch!", ONE] => 1 }, Sigfactory::LibraryNames.in("x.fetch!(1)", ".rb", { "fetch!" => [ONE, PAIR], "size" => [ONE] }))
  end

  # More than FEW names are looked up among the words of a text, and fewer
  # are looked for one at a time.
  def test_many_names_are_found_where_each_is_found_alone
    random = Random.new(7)
    letters = "aZ_9?!=. end
\n\"".chars
    [".rb", ".erb", ".so", ".haml"].each do |kind|
      150.times do
        text = Array.new(random.rand(80)) { letters.sample(random:) }.join
        text += "/rustc/" if random.rand(9).zero?
        asked = (Array.new(120) { Array.new(random.rand(1..7)) { letters.first(7).sample(random:) }.join } + text.scan(/\w+[?!]?/)).uniq.to_h { [_1, [[%w[req a]]]] }
        alone = asked.map { |name, takes| Sigfactory::LibraryNames.in(text, kind, { name => takes }) }.reduce({}, :merge)
        assert_equal alone, Sigfactory::LibraryNames.in(text, kind, asked), [text, kind].inspect
      end
    end
  end
end
