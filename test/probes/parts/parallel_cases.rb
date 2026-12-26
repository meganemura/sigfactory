# frozen_string_literal: true

# A slice copies the outer array. Its elements still refer to the pairs
# that divmod returned. Removing 3 makes the first element 1.5.
pair = lambda do |name, assignment, change|
  source = <<~RUBY
    class Pairs
      def hold = yield

      def first_part
        #{assignment}
        #{change}
        rows.last&.first
      end
    end
  RUBY
  [name, source, "Pairs.new.first_part", "Pairs#first_part"]
end

list = "[7.5].map { |number| number.divmod(2) }"
parallel = "rows, _ = (#{list}), nil"
CASES = [
  pair.call("a slice after parallel assignment", parallel, "rows[0..].last.shift"),
  pair.call("a slice chosen at run time", parallel, "(nil || rows[0..]).last.shift"),
  pair.call("a pair handed out by a block", parallel, "hold { rows.last }.shift"),
  pair.call("a direct change", parallel, "rows.last.shift"),
  pair.call("a slice after a single assignment", "rows = #{list}", "rows[0..].last.shift"),
  pair.call("control: read the slice without changing its pair", parallel, "rows[0..].last.size")
].freeze
