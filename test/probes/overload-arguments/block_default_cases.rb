# Supplying the second argument skips a write to the first parameter.
CASES = [
  ["block parameter supplied", <<~RUBY, "Q.new.get"],
    class Q
      def get = [["s", 0]].map { |label, other = (label = 1)| label }.first
    end
  RUBY
  ["lambda parameter supplied", <<~RUBY, "Q.new.get"],
    class Q
      def get
        f = ->(label, other = (label = 1)) { label }
        f.call("s", 0)
      end
    end
  RUBY
  ["lambda literal default", <<~RUBY, "Q.new.get"],
    class Q
      def get
        f = ->(label, other = 1) { "safe" }
        f.call("s", 0)
      end
    end
  RUBY
].freeze
