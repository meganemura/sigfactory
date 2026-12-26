# frozen_string_literal: true

# A slice or a block can return the same inner tuple after a parallel
# assignment. Shifting it leaves the remainder where the quotient was.
CASES = ["xs, _ = %s, nil", "_, xs = nil, %s", "xs, _ = [%s, nil]", "xs = %s"].product(
  ["xs[0..].last", "xs[0, 1].first", "hold { xs.last }", "xs.last"]
).flat_map do |assignment, via|
  write = format(assignment, "([7.5].map { |x| x.divmod(2) })")
  %w[shift size].map do |action|
    source = "class Q; def hold = yield; def get; #{write}; #{via}.#{action}; xs.last&.first; end; end"
    ["#{write} #{via}.#{action}", source, "Q.new.get"]
  end
end

CASES.concat(["xs[0..].last", "xs[0, 1].first", "hold { xs.last }"].product(%w[shift size]).map do |via, action|
  source = <<~RUBY
    class Q
      def hold = yield
      def get
        xs, _ = [7.5].map { |n| n.divmod(2) }, nil
        #{via}.#{action}
        xs.last&.first
      end
    end
  RUBY
  ["on separate lines via #{via}.#{action}", source, "Q.new.get"]
end)
