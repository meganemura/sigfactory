# frozen_string_literal: true

require "test_helper"

# sigfactory untyped --lines in a small plain project: which method each
# untyped call leads back to, how the code calls it, and the line to write.
class LineAdviceTest < Minitest::Test
  CODE = <<~'RUBY'
    class Parcel
      def initialize(box)
        @box = box
      end

      def label
        lid = @box.lid
        lid.name.strip
      end

      def self.weigh(goods, unit)
        goods.each { |good| good.weight.round }
        unit.upcase
      end

      def self.send_all(list)
        weigh(list, "kg")
        list.size
      end

      def stamp(mark)
        write(mark)
      end

      def sized(size)
        size.floor
      end

      def pack(note) = note.strip

      private

      def write(text)
        [text.strip.upcase]
      end
    end

    class Truck
      def load(goods)
        Parcel.weigh(goods, "g")
        Parcel.new(goods).label
      end
    end
  RUBY

  SIGNATURE = <<~RBS
    class Parcel
      def sized: (Integer size) -> Integer
      def pack: (untyped note) -> String
    end
  RBS

  def rows(code, signature: nil, passed: nil)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "sig"), File.join(dir, "config")])
      File.write(File.join(dir, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      File.write(File.join(dir, "lib/sample.rb"), code)
      File.write(File.join(dir, "sig/sample.rbs"), signature) if signature
      File.write(File.join(dir, "passed.json"), passed.map { "#{JSON.generate(_1)}\n" }.join) if passed
      status, out, err = Shop.sigfactory(dir, "untyped", "--lines", "--json", *(%w[--passed passed.json] if passed))
      assert_equal 0, status, err
      out.lines.to_h { |line| JSON.parse(line).then { [_1.fetch("method"), _1] } }
    end
  end

  def test_calls_lead_back_to_the_parameter_they_come_from
    found = rows(CODE, signature: SIGNATURE)
    assert_equal({ "Parcel.weigh" => 4, "Parcel#initialize" => 3, "Parcel#stamp" => 2, "Parcel.send_all" => 1, "Parcel#pack" => 1 },
                 found.transform_values { _1.fetch("count") })
    # A yes to its question settles each of the first two, and the rest take more.
    assert_equal %w[Parcel#stamp Parcel#pack Parcel.weigh Parcel#initialize Parcel.send_all], found.keys
    assert_equal %w[yes yes think think think], found.values.map { _1.fetch("answer") }
    assert_equal({ "Parcel#initialize" => "constructor", "Parcel.weigh" => "others", "Parcel#stamp" => "unused", "Parcel.send_all" => "unused", "Parcel#pack" => "written" },
                 found.transform_values { _1.fetch("use") })
  end

  def test_the_line_holds_the_types_the_calls_pass
    row = rows(CODE).fetch("Parcel.weigh")
    assert_equal %w[goods unit], row.fetch("parameters")
    assert_equal "def self.weigh: (untyped goods, ::String unit) -> untyped", row.fetch("signature")
  end

  def test_private_is_advised_only_where_the_calls_pass_types
    found = rows(<<~'RUBY')
      class Label
        def print(name)
          trim("a")
          keep(name)
        end

        def trim(text) = [text.strip]

        def keep(text) = [text.strip]
      end
    RUBY
    assert_equal "only its own class calls it, with these types: make it private, or write the line in sig/", found.fetch("Label#trim").fetch("advice")
    assert_equal "only its own class calls it: write the line in sig/; private alone gives no type, as the calls pass untyped values",
                 found.fetch("Label#keep").fetch("advice")
  end

  SHELF = <<~'RUBY'
    class Book
      def title = "Ruby"
      def pages = 3
    end

    class Leaflet
      def title = "Sale"
    end

    class Shelf
      def initialize(book)
        @book = book
      end

      def label = @book.title.strip

      def thick? = @book.pages.positive?
    end

    class Printer
      def print(item, sheet, thing)
        copy = item
        copy.title.strip
        sheet.each { |line| line.pages.round }
        thing.zorp
      end

      def show(work) = cover(work)

      private

      def cover(work)
        work.pages.round
      end
    end
  RUBY

  def test_a_class_with_every_method_the_code_calls_is_suggested
    found = rows(SHELF)
    shelf = found.fetch("Shelf#initialize")
    assert_equal({ "book" => %w[pages title] }, shelf.fetch("asks"))
    assert_equal({ "book" => %w[Book] }, shelf.fetch("candidates"))
    assert_equal "def initialize: (untyped book) -> void", shelf.fetch("signature")
    assert_equal %w[Book], found.fetch("Printer#show").fetch("candidates").fetch("work")
  end

  def test_what_is_made_from_a_value_does_not_count_as_the_value
    printer = rows(SHELF).fetch("Printer#print")
    assert_equal({ "item" => %w[title], "sheet" => %w[each], "thing" => %w[zorp] }, printer.fetch("asks"))
    assert_equal({ "item" => %w[Book Leaflet] }, printer.fetch("candidates"))
  end

  # A row of `sigtap run --untyped --json`.
  def seen(method, parameter, shapes)
    { "untyped" => { "method" => method, "where" => "argument #{parameter}", "given" => shapes.keys, "calls" => shapes.values.sum(&:first), "at" => "lib/sample.rb:1", "seen" => shapes } }
  end

  def test_what_the_tests_passed_decides_what_is_left_for_a_person
    passed = [
      seen("Shelf#initialize", "book", { "Book" => [2, "test/shelf_test.rb:4"], "nil" => [1, "test/shelf_test.rb:9"] }),
      seen("Printer#print", "item", { "Leaflet" => [3, "test/printer_test.rb:5"] }),
      seen("Printer#print", "sheet", { "Array" => [1, "test/printer_test.rb:8"], "Array[Book]" => [2, "test/printer_test.rb:5"] }),
      seen("Printer#print", "thing", { "PrinterTest::Thing" => [3, "test/printer_test.rb:5"] })
    ]
    found = rows(SHELF, passed:)
    shelf = found.fetch("Shelf#initialize")
    assert_equal ["yes", "def initialize: (::Book? book) -> void"], shelf.values_at("answer", "line_if_yes")
    assert_equal({ "type" => "Book", "calls" => 2, "from" => "test/shelf_test.rb:4" }, shelf.fetch("passed").fetch("book").first)
    # A class of the test's own is no type for a signature.
    assert_equal ["choose", nil], found.fetch("Printer#print").values_at("answer", "line_if_yes")
    assert_equal "def show: (::Book work) -> untyped", found.fetch("Printer#show").fetch("line_if_yes")
  end

  def test_a_shape_is_a_type_only_where_each_name_in_it_is_one
    plain = Set["Book", "String"]
    type = ->(shape) { Sigfactory::PassedValues.type(shape, plain) }
    assert_equal "::Array[::Book | nil]", type.("Array[Book | nil]")
    assert_equal "::Hash[::String, ::Array[bool]]", type.("Hash[String, Array[bool]]")
    ["Array[Hash]", "Array", "Set", "Array[Till]", "(anonymous class)", "Set[Book]"].each { assert_nil type.(_1), _1 }
  end

  def test_a_question_says_where_each_class_was_seen
    shape = ->(type, calls, from) { Sigfactory::PassedValues::Shape.new(type:, calls:, from:) }
    row = Sigfactory::LineAdvice::Row.new(count: 1, method: "Shelf#initialize", path: "lib/shelf.rb", line: 2, parameters: %w[book out], use: "constructor",
                                          passes: "untyped", signature: "def initialize: (untyped book, untyped out) -> void",
                                          asks: { "book" => %w[title] }, candidates: { "book" => %w[Printed] },
                                          passed: { "book" => [shape.("Book", 2, "test/a_test.rb:4"), shape.("Leaflet", 1, "test/b_test.rb:7")], "out" => [shape.("StringIO", 3, "test/a_test.rb:4")] },
                                          answer: "choose", line_if_yes: nil)
    assert_equal <<-TEXT.chomp, row.to_s.lines.last(3).join
    is book always Book or Leaflet? the tests passed Book in 2 calls, first from test/a_test.rb:4; Leaflet in 1 call, first from test/b_test.rb:7
    or any Printed? the code calls title on it
    is out always StringIO? the tests passed only StringIO in 3 calls, first from test/a_test.rb:4 (a test often passes a StringIO where the program passes an IO)
    TEXT
  end

  def test_a_file_that_is_no_report_is_refused
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "passed.json"), "3 findings\n")
      status, _, err = Shop.sigfactory(dir, "untyped", "--lines", "--passed", "passed.json")
      assert_equal 2, status
      assert_includes err, "passed.json is no report of sigtap"
      assert_equal 2, Shop.sigfactory(dir, "untyped", "--passed", "passed.json").first
    end
  end

  def test_the_suggestion_is_printed_as_a_question
    row = Sigfactory::LineAdvice::Row.new(count: 1, method: "Shelf#initialize", path: "lib/shelf.rb", line: 2, parameters: %w[book], use: "constructor",
                                          passes: "untyped", signature: "def initialize: (untyped book) -> void",
                                          asks: { "book" => %w[pages title] }, candidates: { "book" => %w[Book Leaflet] },
                                          passed: {}, answer: "choose", line_if_yes: nil)
    assert_equal "    is book a Book or Leaflet? the code calls pages, title on it", row.to_s.lines.last
  end
end
