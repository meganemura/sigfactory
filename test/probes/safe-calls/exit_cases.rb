# frozen_string_literal: true

# When find misses, the safe call skips to_s and the early return.
# The final read still sees nil. A successful lookup takes the other path.
CASES = [false, true].map do |match|
  source = <<~RUBY
    class Q
      def get
        x = [1].find { #{match} }
        x&.to_s and return 0
        x
      end
    end
  RUBY
  ["safe call before return, match #{match}", source, "Q.new.get"]
end
