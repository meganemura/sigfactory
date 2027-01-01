# frozen_string_literal: true

# Compare the same read with and without a call that changes its list.
sources = {
  "a literal returned to a caller" => <<~RUBY,
    class Q
      def pair = [1, 2]
      def get = one(pair)
      private def one(p)
        poke(p)
        p[1]
      end
      def poke(p) = p[1] = 'x'
    end
  RUBY
  "assignment in the condition" => <<~RUBY,
    class Q
      def poke(p) = p[1] = 1
      def get
        if (p = 'a-b'.partition('-'))
          poke(p)
          p[1]
        end
      end
    end
  RUBY
  "taking apart the accumulator" => <<~RUBY
    class Q
      def poke(p) = p.push('x')
      def get
        p = [1]
        poke(p)
        (1..1).each_with_object(p) { |i, (b, c)| return c }
        1
      end
    end
  RUBY
}
fresh = <<~RUBY
  class Q
    def pair = [1, 2]
    def get
      [1].each_with_object(pair) { |i, (a, b)| return b }
      1
    end
  end
RUBY
CASES = sources.flat_map do |name, text|
  [[name, text, "Q.new.get"], ["#{name} without a write", text.sub(/^ +poke\(p\)$/, ""), "Q.new.get"]]
end.push(["a fresh list passed straight to iteration", fresh, "Q.new.get"]).freeze
