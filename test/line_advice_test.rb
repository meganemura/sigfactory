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
        text.strip.upcase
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

  def rows(code, signature: nil)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "sig"), File.join(dir, "config")])
      File.write(File.join(dir, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      File.write(File.join(dir, "lib/sample.rb"), code)
      File.write(File.join(dir, "sig/sample.rbs"), signature) if signature
      status, out, err = Shop.sigfactory(dir, "untyped", "--lines", "--json")
      assert_equal 0, status, err
      out.lines.to_h { |line| JSON.parse(line).then { [_1.fetch("method"), _1] } }
    end
  end

  def test_calls_lead_back_to_the_parameter_they_come_from
    found = rows(CODE, signature: SIGNATURE)
    assert_equal({ "Parcel.weigh" => 4, "Parcel#initialize" => 3, "Parcel#stamp" => 2, "Parcel.send_all" => 1, "Parcel#pack" => 1 },
                 found.transform_values { _1.fetch("count") })
    assert_equal %w[Parcel.weigh Parcel#initialize Parcel#stamp Parcel#pack Parcel.send_all], found.keys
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

        def trim(text) = text.strip

        def keep(text) = text.strip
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

  def test_the_suggestion_is_printed_as_a_question
    row = Sigfactory::LineAdvice::Row.new(count: 1, method: "Shelf#initialize", path: "lib/shelf.rb", line: 2, parameters: %w[book], use: "constructor",
                                          passes: "untyped", signature: "def initialize: (untyped book) -> void",
                                          asks: { "book" => %w[pages title] }, candidates: { "book" => %w[Book Leaflet] })
    assert_equal "    is book a Book or Leaflet? the code calls pages, title on it", row.to_s.lines.last
  end
end
