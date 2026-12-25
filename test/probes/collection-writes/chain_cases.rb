# frozen_string_literal: true

# A call hands a list that no name holds to a block that changes it. Which
# names lead to the list is read from the whole chain, except an argument that
# holds no list by its type. The rounds decide each type: `last` reads what the
# block may have changed.
FORMS = [
  ["no change", "[1, 2].tap { it.size }", "@rows.last"],
  ["what leads to no list keeps its type", "[1, 2].first(limit).tap { it.push(\"x\") }", "over?(1)"],
  ["the list in a list", "[@rows].first.tap { it.push(\"x\") }", "@rows.last"],
  ["the list by a method that gives its argument", "same(@rows).tap { it.push(\"x\") }", "@rows.last"],
  ["the list by a splat", "second(*[1], @rows).tap { it.push(\"x\") }", "@rows.last"],
  ["the list by a keyword", "keyed(k: @rows).tap { it.push(\"x\") }", "@rows.last"],
  ["the list as the default of a fetch", "{ a: [1] }.fetch(:b, @rows).tap { it.push(\"x\") }", "@rows.last"],
  ["the list in a hash read by a flat key", "{ 1 => @rows }.fetch(limit - 1).tap { it.push(\"x\") }", "@rows.last"],
  ["the list inside a flat argument", "[1, 2].first(@rows.tap { it.push(\"x\") }.size)", "@rows.last"],
  ["the list by a block of a flat argument", "[1].first([1].sum { |one| @rows.tap { it.push(\"x\") }; one })", "@rows.last"],
  ["the list by a condition", "same(limit > 1 ? @rows : [2]).tap { it.push(\"x\") }", "@rows.last"],
  ["the list by a call on one line with a flat one", "same(limit); same(@rows).tap { it.push(\"x\") }", "@rows.last"],
  ["the list by the same call with a flat argument", "[same(limit), same(@rows)].last.tap { it.push(\"x\") }", "@rows.last"],
  ["the list by a write in the argument", "same(@other = @rows).tap { it.push(\"x\") }", "@rows.last"],
  ["the list by an object that holds it", "same(Held.new(@rows)).items.tap { it.push(\"x\") }", "@rows.last"]
].freeze

CASES = FORMS.map do |name, change, read|
  [name, { "probe.rb" => <<~RUBY }, "Q.new.then { |q| q.change; q.go }", "Q#go"]
    class Held
      attr_reader :items

      def initialize(items) = @items = items
    end

    class Q
      def initialize
        @limit = 2
        @rows = [1]
      end

      def change
        #{change}
        nil
      end

      def over?(count) = limit > count
      def go = #{read}

      private

      def limit = @limit
      def same(one) = one
      def second(_, one) = one
      def keyed(k:) = k
    end
  RUBY
end
