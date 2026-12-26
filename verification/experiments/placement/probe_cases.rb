# frozen_string_literal: true

# The value the callee stores, with the keyword before and after a splat.
CASES = {
  "empty" => "k: 1, **{}",
  "empty after options" => "**opts, k: 1, **{}",
  "unknown after empty" => "k: 1, **{}, **opts",
  "occupied" => "k: 1, **{k: 's'}",
  "unknown" => "k: 1, **opts",
  "dynamic" => "k: 1, key => 's'"
}.map do |label, args|
  text = <<~RUBY
    class Q
      def go(opts, key)
        take(#{args})
      end
      def get = @held
      private def take(k:)
        @held = k
        nil
      end
    end
  RUBY
  [label, text, "q = Q.new; q.go({k: 's'}, :k); q.get", "Q#get"]
end.freeze
