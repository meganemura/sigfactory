# frozen_string_literal: true

# A def reads a local that a block, or a rescue, writes again. Where the
# checker types every write, the result is the union of the writes.
WRITTEN_AGAIN = <<~RUBY
  class Shelf
    def initialize(open, name) = (@open = open; @name = name)
    def open? = @open == true
    def label = "x"
  end

  class Q
    def shelves = [Shelf.new(true, "a"), Shelf.new(false, "b")]

    def last_open
      found = nil
      shelves.each { |shelf| found = shelf if shelf.open? }
      found
    end

    def count_open
      total = 0
      shelves.each { |shelf| total += 1 if shelf.open? }
      total
    end

    def of_two_classes
      found = 1
      shelves.each { |shelf| found = shelf.label }
      found
    end

    def in_a_rescue
      kind = "ok"
      begin
        Integer("x")
      rescue ArgumentError
        kind = :bad
      end
      kind
    end
  end
RUBY

CASES = %w[last_open count_open of_two_classes in_a_rescue].map do |name|
  ["#{name} writes again", WRITTEN_AGAIN, "Q.new.#{name}", "Q##{name}"]
end.freeze
