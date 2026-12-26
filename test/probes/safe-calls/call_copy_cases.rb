# frozen_string_literal: true

# The skipped exit can leave nil in a value copied through another call.
CASES = ["item.itself", "[item].first", "item.then { |v| v }", "{ k: item }.fetch(:k)", "item.tap {}",
         "item.public_send(:itself)", "item.method(:itself).call"].product(
           ["item", "copy"], [true, false]
         ).map do |via, receiver, read_copy|
  read = receiver == "item" ? "copy" : "item"
  body = "copy = #{via}; #{receiver}&.to_s and return 0; #{read_copy ? read : 2}"
  [body, "class Q; def get; item = [1].find { false }; #{body}; end; end", "Q.new.get"]
end.freeze
