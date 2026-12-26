# frozen_string_literal: true

# A library holds a constant of the name too: IO::Buffer has a PAGE_SIZE, and
# Rack a CONTENT_LENGTH. It counts where code of the app can find it, as below
# a module of the library. The others hold values beside literals, whose class
# the text settles.
SHOP = { "write" => {
  "app/models/near_probe.rb" => <<~SRC,
    class NearProbe
      PAGE_SIZE = "a4"
      def size = PAGE_SIZE
      def own = self.class::PAGE_SIZE
      class << self
        def held = PAGE_SIZE
      end
    end
  SRC
  "app/models/mixed_probe.rb" => <<~SRC,
    class MixedProbe
      include Rack
      EARLY = [CONTENT_LENGTH].first
      CONTENT_LENGTH = 1
      def self.early = EARLY
      def length = CONTENT_LENGTH
    end
  SRC
  "app/models/made_probe.rb" => <<~SRC,
    class MadeProbe
      WAIT = 5.minutes
      ROOM = 2.megabytes
      TWICE = ROOM * 2
      MARK = "<b>".html_safe
      LOG = Rails.root.join("log", "a.log")
      LOCK = Mutex.new
      STOCK = Mutex.new
      private_constant :STOCK
      ONLY = new
      ODD = OddProbe.new
      STEADY = PaceProbe.new
      COUNTED = CountedProbe.new
      SEEN = Set.new
      BY = ENV["NO_SUCH_NAME"] ? 1.hour : 3
      def self.wait = WAIT
      def self.room = ROOM
      def self.twice = TWICE
      def self.mark = MARK
      def self.log = LOG
      def self.lock = LOCK
      def self.stock = STOCK
      def self.only = ONLY
      def self.odd = ODD
      def self.plain = STEADY
      def self.counted = COUNTED
      def self.seen = SEEN
      def self.by = BY
    end
  SRC
  "app/models/pace_probe.rb" => "class PaceProbe\nend\n",
  "app/models/counted_probe.rb" => "class CountedProbe\n  def coerce(other) = [other, 1]\nend\n",
  "app/models/odd_probe.rb" => "class OddProbe\n  def self.new = :odd\nend\n",
  "app/models/listed_probe.rb" => <<~SRC
    class ListedProbe
      SIZES = %w[s m] + %w[l]
      KNOWN = SIZES.to_set
      FIRST = SIZES.index_by(&:first)
      NAMES = FIRST.keys
      EARLY_END = SIZES.map { break 7 if _1 == "m" }
      LONE = SIZES.first
      def self.sizes = SIZES
      def self.known = KNOWN
      def self.first = FIRST
      def self.names = NAMES
      def self.early_end = EARLY_END
      def self.lone = LONE
    end
  SRC
} }.freeze
CASES = [
  ["a library's constant that no code can find", nil, "'a4'", "NearProbe#size"],
  ["through the class of the object", nil, "'a4'", "NearProbe#own"],
  ["in the body of the class's own class", nil, "'a4'", "NearProbe.held"],
  ["read before the write, from a module mixed in", nil, "'content-length'", "MixedProbe.early"],
  ["the module mixed in holds one", nil, "1", "MixedProbe#length"],
  ["a time", nil, "module ActiveSupport; class Duration; end; end; ActiveSupport::Duration.new", "MadeProbe.wait"],
  ["a size", nil, "2", "MadeProbe.room"],
  ["another constant", nil, "2", "MadeProbe.twice"],
  ["a safe text", nil, "module ActiveSupport; class SafeBuffer < String; end; end; ActiveSupport::SafeBuffer.new", "MadeProbe.mark"],
  ["a path", nil, "require 'pathname'; Pathname('a')", "MadeProbe.log"],
  ["a lock", nil, "Mutex.new", "MadeProbe.lock"],
  ["a lock that is private", nil, "Mutex.new", "MadeProbe.stock"],
  ["an object of the class itself", nil, "class MadeProbe; end; MadeProbe.new", "MadeProbe.only"],
  ["an object of another class", nil, "class PaceProbe; end; PaceProbe.new", "MadeProbe.plain"],
  ["an object that stands in for a number", nil, "class CountedProbe; end; CountedProbe.new", "MadeProbe.counted"],
  ["a new of its own", nil, ":odd", "MadeProbe.odd"],
  ["a class with type parameters", nil, "Set.new", "MadeProbe.seen"],
  ["one of two", nil, "3", "MadeProbe.by"],
  ["two lists", nil, "['s']", "ListedProbe.sizes"],
  ["a set of a list", nil, "Set.new", "ListedProbe.known"],
  ["a table of a list", nil, "{ 's' => 's' }", "ListedProbe.first"],
  ["the keys of a table", nil, "['s']", "ListedProbe.names"],
  ["a block that breaks", nil, "7", "ListedProbe.early_end"],
  ["one of a list", nil, "'s'", "ListedProbe.lone"]
].freeze
