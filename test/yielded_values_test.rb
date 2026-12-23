# frozen_string_literal: true

require "test_helper"

# `words.each_with_index.map { |word| word.upcase }`: the enumerator yields
# two values, and a block with one parameter takes the first.
class YieldedValuesTest < Minitest::Test
  # Each call of the two kinds as the checker finds it.
  def calls(text, type: "::Enumerator[[::String, ::Integer], ::Array[::String]]", owner: "::Enumerable")
    text.lines.flat_map.with_index(1) do |line, at|
      line.scan(/\.(\w+\??)/).flatten.map do |name|
        Sigfactory::Parameters::Call.new(path: "a.rb", line: at, name: name, kind: "typed", receiver: "send", receiver_type: type, reached: ["#{owner}##{name}"],
                                         arguments: [], keywords: {}, spread: nil)
      end
    end
  end

  def written(text, **) = Sigfactory::YieldedValues.new(text, calls(text, **)).written

  def test_the_block_that_says_it_takes_the_first
    {
      "é.each_with_index.map { |a| a.up }" => "é.each_with_index.map { |a,|a.up }",
      "b.each.with_index(1).each do |a|\n  a.up\nend" => "b.each.with_index(1).each do |a,|\n  a.up\nend",
      "b.each_with_object([]).to_h { |a| [a, 1] }" => "b.each_with_object([]).to_h { |a,|[a, 1] }",
      "b.each_with_index.map { |a|a.up }" => "b.each_entry     .map { |a|a.up }",
      "é.each_with_index.map { _1.up }" => "é.each_entry     .map { _1.up }",
      "b.each.with_index(1).to_h { [_1.up, 1] }" => "b.each.each_entry   .to_h { [_1.up, 1] }",
      "b.each_with_object({ a: [] }).any? { _1.up }" => "b.each_entry                 .any? { _1.up }",
      "b.each_with_index.each { _1.up }" => "b.each_entry     .each { _1.up }"
    }.each do |text, expected|
      assert_equal expected, written(text), text
      assert_match Sigfactory::YieldedValues::MAY, text
      next if text.end_with?("|\n  a.up\nend")

      assert_equal text.size, written(text).size, text
    end
  end

  def misread(text, **) = Sigfactory::YieldedValues.new(text, calls(text, **)).misread

  def test_a_def_that_holds_such_a_block_gives_no_type
    text = "def get\n  pairs = b.each_with_index\n  @a = pairs.map { |a| keep(a) }\nend\n"
    reason = "the block of `map` on line 3 takes the first of two values, and the checker reads both"
    assert_equal [{ 1 => reason }, Set[2, 3]], misread(text)
    [
      "b.each_with_index.map { |a| a }", "b.each_with_index.map { |a = 1| a }", "b.each_with_index.map { |a; c| a }", "b.each_with_index.map { |*a| a }", "b.each_with_index.map { _1 }",
      "b.each_with_index.map(&c)", "b.each_with_object(c.d).map { _1 }", "b.each_with_index.uniq { |a| a }", "b.each_with_index.lazy.map { |a| a }",
      "for a in b do c end", "for a in b.each_with_index do c end"
    ].each { |line| assert_equal [2], misread("\ndef get = #{line}").first.keys, line }
    assert_equal [1], misread("a.map { |a| a }", type: "::Enumerator::Lazy[[::String, ::Integer], nil]").first.keys
  end

  def test_a_def_whose_blocks_take_what_the_checker_reads_keeps_its_type
    [
      "b.each_with_index.map { |a, i| a }", "b.each_with_index.map { |a,| a }", "b.each_with_index.map { _1 + _2 }", "b.each_with_index.map { 1 }", "b.each_with_index.map(&:up)",
      "b.each_with_index.select { |a| a }", "b.each_with_index.sort_by { |a| a }", "for a, i in b.each_with_index do c end", "for a in [1] do c end"
    ].each { |line| assert_empty misread("def get = #{line}").first, line }
    assert_empty misread("def get = b.map { |a| a }", type: "::Array[[::String, ::Integer]]").first
    # A Hash hands the block one Array.
    text = "b.each_pair\n  .map { |a| a }"
    hash = calls(text).map { _1.line == 1 ? _1.with(receiver_type: "::Hash[::String, ::Integer]") : _1 }
    assert_empty Sigfactory::YieldedValues.new(text, hash).misread.first
  end

  def test_it_is_read_as_the_first
    skip "`it` is Ruby 3.4's" if RUBY_VERSION < "3.4"

    assert_equal "b.each_entry     .map { it.up(it) }", written("b.each_with_index.map { it.up(it) }")
    assert_equal "b.each_entry     .map { c.each { it } + it }", written("b.each_with_index.map { c.each { it } + it }")
  end

  def test_every_other_block_stays
    [
      "b.each_with_index.map { |a, i| a }", "b.each_with_index.map { |a,| a }", "b.each_with_index.map { |*a| a }", "b.each_with_index.map { |(a, i)| a }", "b.each_with_index.map { |a = 1| a }",
      "b.each_with_index.map { |a; c| a }", "b.each_with_index.map { _1 + _2 }", "b.each_with_index.map { 1 }", "b.each_with_index.map(&:up)",
      # `each` gives back what `with_index` was written on, and `each_entry`
      # would drop what the argument says.
      "b.each.with_index(1).each { _1.up }", "b.each_with_object(c.d).map { _1.up }",
      # These give back the pairs.
      "b.each_with_index.take_while { _1.up }", "b.each_with_index.uniq { _1.up }", "b.each_with_index.uniq { |a|a.up }",
      # These hand the pair on as an Array.
      "b.each_with_index.select { |a| a.last }", "b.each_with_index.sort_by { |a| a.last }", "b.each_with_index.group_by { |a| a.last }",
      "b.each_with_index.to_a.map { |a| a.last }", "b.each_with_index { |a| a }.map { |a| a }", "b.each_slice(2).map { |a| a.last }", "b.map { |a| a.last }",
      "b.each_with_index.map { |a| a"
    ].each { |text| assert_nil written(text), text }
    text = "b.each_with_index.map { |a| a.up }"
    assert_nil written(text, owner: "::Desk"), "a method of the app's own"
    assert_nil written(text, type: "::Enumerator::Lazy[[::String, ::Integer], void]")
    assert_nil written(text, type: "::Array[[::String, ::Integer]]")
    assert_nil Sigfactory::YieldedValues.new(text, []).written, "a call the checker did not settle"
  end

  # The judge is Ruby: the parameter holds what `|value,|` holds.
  def test_ruby_hands_the_block_the_first
    sources = [-> { %w[a b] }, -> { [[1, 2], [nil]] }, -> { { a: 1 } }, -> { 1..3 }, -> { %w[a b].each_slice(2) }, -> { { a: 1 }.each }, -> { %w[a].each_with_index }, -> { Struct.new(:a, :b).new(1, [2, 3]) }]
    { each_with_index: [], with_index: [1], each_with_object: [[]], with_object: [[]] }.each do |pairs, arguments|
      sources.each_with_index do |source, i|
        next unless source.call.respond_to?(pairs)

        Sigfactory::YieldedValues::HANDS.each do |name|
          one = []
          first = []
          entries = []
          source.call.public_send(pairs, *arguments).public_send(name) { |value| (one << value) && [1, 2] }
          source.call.public_send(pairs, *arguments).public_send(name) { |value,| (first << value) && [1, 2] }
          source.call.each_entry.public_send(name) { |value| (entries << value) && [1, 2] }
          assert_equal [first, entries], [one, one], "#{i} #{pairs} #{name}"
          refute_empty one
        end
      end
    end
  end

  # The judge is Ruby: the call gives the same with the words written in.
  def test_the_call_gives_what_it_gave
    sources = ["%w[a b a]", "[[1, 2], [nil]]", "(1..3)", "{ a: 1 }"]
    edited = Sigfactory::YieldedValues::HANDS.product(%w[each_with_index each_with_object([])], sources, ["{ [_1, 1] }", "{ |a|[a, 1] }", "{ |a| [a, 1] }", "{ _1.nil? }"]).count do |name, pairs, source, block|
      next if name == "to_h" && block.include?("nil?")

      text = "#{source}.#{pairs}.#{name} #{block}"
      found = written(text) or next
      assert_equal [eval(text)], [eval(found)], "#{text} as #{found}"
      true
    end
    assert_operator edited, :>, 300
  end

  def test_what_may_replace_the_methods
    ["class Enumerator\n  def map = 1\nend", "Enumerable.define_method(name) { 1 }", "class Array\n  alias each_with_index each\nend", "Enumerator.prepend(Late)", "module M\n  refine(Enumerator) { def map = 1 }\nend"].each { |text| refute Sigfactory::YieldedValues.own?({ "a.rb" => text }), text }
    ["class Desk\n  def map = 1\nend", "class Desk\n  define_method(name) { 1 }\nend", "b.map { 1 }", "load File.join(path, name)"].each { |text| assert Sigfactory::YieldedValues.own?({ "a.rb" => text }), text }
  end

  DESK = <<~RUBY
    class Desk
      def right(id)
        words = "a b".split
        words.each_with_index.map { |word| word.upcase }
        words.each.with_index(1).flat_map { _1.upcase.chars }
        words.each_with_index.sort_by { |pair| pair.last }
        words
          .each_with_index
          .each do |word|
            word.upcase
          end
        note = Customer.find_by(id: id)
        note ||= raise(ArgumentError)
        note.name
      end

      def wrong(id)
        words = "a b".split
        words.each_with_index.map { |word| word.upcse }
        words.each_with_index.map { _1.upcase.chrs }
        words.each_with_index.map { |pair| pair.join }
        words.each_with_index.sort_by { |word| word.upcase }
      end
    end
  RUBY

  def test_the_check
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/desk.rb"), DESK)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/desk.rb")
      found = out.scan(%r{^app/models/desk\.rb:(\d+):(\d+): \[\w+\] (.*)}).map { |line, column, words| [line.to_i, column.to_i, words] }
      lines = DESK.lines
      at = ->(text, word) { lines.index { _1.include?(text) }.then { |line| [line + 1, lines[line].index(word)] } }
      assert_equal [
        [*at.("word.upcse", "upcse"), "Type `::String` does not have method `upcse`"],
        [*at.("upcase.chrs", "chrs"), "Type `::String` does not have method `chrs`"],
        [*at.("pair.join", "join"), "Type `::String` does not have method `join`"],
        [*at.("sort_by { |word|", "upcase"), "Type `[::String, ::Integer]` does not have method `upcase`"]
      ], found, out + err
    end
  end
  # The check reads a file again for a test of a reader (`coupon&.percent`).
  # It must read the word as a word there too, or the nil of the word below,
  # which stands, would count as gone.
  def test_a_later_pass_reads_the_same_text
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      order = File.join(dir, "app/models/order.rb")
      plain = File.read(order)
      File.write(order, plain.sub(/^end\s*\z/, "  def later\n    coupon.code if coupon&.percent\n    [note].each_with_index.map { |one| one.first }\n  end\nend\n"))
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/order.rb")
      line = File.readlines(order).index { _1.include?("|one|") } + 1
      assert_match(/^app\/models\/order\.rb:#{line}:\d+: \[error\] Type `\(::String \| nil\)` does not have method `first`$/, out, out + err)
    end
  end
end
