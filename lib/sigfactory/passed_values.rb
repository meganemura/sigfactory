# frozen_string_literal: true
# rbs_inline: enabled

require "json"

module Sigfactory
  # Pure: the JSON lines of a sigtap report (`sigtap run --untyped`) in, what
  # the calls of that run gave each untyped parameter out. sigtap watches the
  # project's own tests, so this says what a test passed and where, which a
  # person reads before writing a type. It is never a type by itself: a run
  # shows some of the values a method takes. It knows sigtap's rows and
  # nothing of sigtap, files, or RBS.
  class PassedValues
    # One shape the calls gave, as sigtap spells it, how many calls gave it,
    # and the line of the first. An older sigtap says neither of the last two.
    Shape = Data.define(
      :type, #: String
      :calls, #: Integer?
      :from #: String?
    )

    # What sigtap lists after the shapes when the calls gave more.
    MORE = "..."

    # @rbs @given: Hash[[String, String], Array[Shape]]

    # A shape as a type of RBS, nil where it names a class that is no type by
    # its name alone, such as the Hash of `Array[Hash]`, or one no signature
    # declares. sigtap reads the first few elements of a collection, two
    # levels deep, so a shape may leave out what comes later.
    # @rbs shape: String
    # @rbs plain: Set[String] -- the classes whose name alone is a type
    #: (String, Set[String]) -> String?
    def self.type(shape, plain)
      return nil unless shape.match?(/\A[\w:|\[\], ]+\z/)

      known = shape.scan(/[A-Z][\w:]*\[?/).map(&:to_s).all? { |name| name.end_with?("[") ? %w(Array[ Hash[).include?(name) : plain.include?(name) }
      shape.gsub(/\b(?<!:)[A-Z][\w:]*/) { "::#{_1}" } if known
    end

    # The rows of a report. A text that is no such report raises.
    #: (String) -> PassedValues
    def self.read(text)
      given = {} #: Hash[[String, String], Array[Shape]]
      text.each_line do |line|
        next if line.strip.empty?

        row = JSON.parse(line)
        raise JSON::ParserError, "a line that is no row of sigtap" unless row.is_a?(Hash)

        place = row["untyped"] or next
        name = place.fetch("where")[/\Aargument (.+)\z/, 1] or next
        seen = place["seen"] || {} #: Hash[String, [Integer, String?]]
        given[[place.fetch("method"), name]] = place.fetch("given").map { |type| Shape.new(type:, calls: seen.dig(type, 0), from: seen.dig(type, 1)) }
      end
      new(given)
    end

    #: (?Hash[[String, String], Array[Shape]]) -> void
    def initialize(given = {})
      @given = given
    end

    # What the calls gave a parameter, most calls first, nil where no call
    # of the run reached the method.
    # @rbs method: String
    # @rbs parameter: String
    #: (String, String) -> Array[Shape]?
    def of(method, parameter) = @given[[method, parameter]]&.sort_by { [_1.type == MORE ? 1 : 0, -(_1.calls || 0), _1.type] }

    # The names of the classes the calls gave.
    #: () -> Array[String]
    def names = @given.each_value.flat_map { |shapes| shapes.flat_map { _1.type.scan(/[A-Z][\w:]*/).map(&:to_s) } }.uniq
  end
end
