# frozen_string_literal: true

require "test_helper"

# A nil that a parameter's type holds and that no caller hands on.
class HandedNilsTest < Minitest::Test
  # Each line that has to stay reported says so.
  ORDERS = <<~'RUBY'
    class Orders
      def one(line)
        list = "#{line}".split(",")
        ship(list.first) if list.one?
      end

      def left_early(line)
        list = "#{line}".split(",")
        return if list.empty?

        tagged(list.last)
        pack(label: ENV["SHOP"]) if ENV.key?("SHOP")
      end

      def through(line)
        list = "#{line}".split(",")
        pass(list.first) if list.size > 0
      end

      def two_on_a_line(line)
        list = "#{line}".split(",")
        puts tagged(list.first), tagged(list.last) if list.any?
      end

      def made(line)
        list = "#{line}".split(",")
        Parcel.new(list.first) if list.any?
      end

      def kept(line)
        list = "#{line}".split(",")
        Label.new(list.first) if list.any?
        Stamp.new(list.first) if list.any?
        Crate.new(list.first)
      end

      def unasked(line)
        list = "#{line}".split(",")
        weigh(list.first) if list.any?
        weigh(list.last)
      end

      def found(line)
        send_off("#{line}".split(",").find { |word| word == "a" })
      end

      def emptied(line)
        list = "#{line}".split(",")
        return if list.empty?

        list.clear
        mark(list.first)
      end

      def far(line)
        list = "#{line}".split(",")
        relay(list.first)
      end

      def misspelled(line)
        list = "#{line}".split(",")
        sealed(list.first) if list.any?
      end

      def written(line)
        list = "#{line}".split(",")
        reopen(list.first) if list.any?
      end

      def matched(line)
        prices = { "a" => "#{line}" }
        price(prices["a"]) if prices.key?("a")
        piped(prices["a"]) if prices.key?("a")
        found = "#{line}".match(/(?<word>\w+)(?<rest> x)?/) or return
        head(found[:word])
        tail(found[:rest])
      end

      def left_out(line)
        list = "#{line}".split(",")
        fetch(list.first, size: 3)
        fetch("a")
        fetch(list.first) if list.any?
        stock(list.first, size: 3)
        stock(list.last)
        count(list.first, 3)
        count("a")
        total(list.first)
        total("a", 3)
        spell(list.first, size: 3)
        spell("a")
        label(list.first, size: 3)
        label("a")
        stamped(list.first, size: 3)
        stamped("a")
        named(list.first, size: 3)
        named("a")
        based(list.first, size: "3")
        based("a")
      end

      private

      def ship(word)
        puts word.upcase
        File.join("a", word)
      end

      def pack(label:) = label.upcase

      def pass(word) = passed(word)
      def passed(word) = word.upcase
      def tagged(word) = word.upcase
      def weigh(word) = word.upcase # stays
      def send_off(word) = word.upcase # stays
      def mark(word) = word.upcase # stays
      def relay(word) = relayed(word)
      def relayed(word) = word.upcase # stays

      def price(word) = word.upcase

      # The hash of pids refuses the nil, which says nothing of the word.
      def piped(word)
        row = { pid: IO.popen("true") { |out| out.pid } }
        row[:note] = nil
        word.upcase
      end
      def fetch(word, size: word.size) = "#{word}#{size}"
      def stock(word, size: word.size) = "#{word}#{size}" # stays
      def count(word, size = word.size) = "#{word}#{size}"
      def total(word, size = word.size) = "#{word}#{size}" # stays
      def spell(word, size: word.siez) = "#{word}#{size}" # stays
      # What a default rules out says nothing of the callers that pass it.
      def label(word, size: word.size)
        "#{word.upcase}#{size}" # stays
      end

      def stamped(word, size: word.size,
                  mark: word.upcase) # stays
        "#{size}#{mark}"
      end

      def named(word, size: word.size > 1 ? word.size : 1)
        "#{word.size}#{size}" # stays
      end

      def based(word, size: File.basename(word))
        "#{word.upcase}#{size}" # stays
      end
      def head(word) = word.upcase
      def tail(word) = word.upcase # stays

      def sealed(word)
        puts word.upcase
        puts word.upcaes # stays
      end

      def reopen(word)
        puts word.upcase # stays
        word = "a".byteslice(1)
        word
      end
    end

    class Parcel
      def initialize(word)
        @size = word.size
      end
    end

    class Label
      attr_reader :text

      def initialize(text)
        @text = text
      end

      def shout = text.upcase
      def size = @text.size
      def again = text.siez # stays
    end

    class Stamp
      def initialize(ink)
        @ink = ink
      end

      def dry
        @ink = nil
      end

      def size = @ink.size # stays
    end

    class Crate
      def initialize(wood)
        @wood = wood
      end

      def size = @wood.size # stays
    end
  RUBY

  def test_a_nil_that_each_caller_rules_out
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "orders.gemspec" => "Gem::Specification.new { |s| s.name = %(orders) }", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n", "lib/orders.rb" => ORDERS }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      # The types say what the callers' values are by their own types.
      written = Dir[File.join(root, "sig/sigfactory/*.rbs")].sort.map { File.read(_1) }.join
      %w[ship passed tagged weigh send_off mark relayed sealed reopen].each { assert_match(/def #{_1}: \(::String \| nil word\)/, written) }
      assert_match(/def pack: \(label: ::String \| nil\)/, written)
      assert_equal 4, written.scan(/def initialize: \(::String \| nil/).size
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      stays = ORDERS.lines.each_with_index.filter_map { |line, at| at + 1 if line.include?("# stays") }
      assert_equal stays, out.scan(/orders\.rb:(\d+):\d+: \[error\] Type `[^`]*nil\)` does not have method/).flatten.map(&:to_i), out + err
      assert_equal stays.size, out.lines.grep(/\[error\]/).size, out + err
    end
  end
end
