# frozen_string_literal: true

# The receiver can still be nil when the same value is read by another name.
CASES = %w[top number rank].flat_map do |name|
  ["self.#{name}", "#{name}()", "@#{name}", name].product([name, "@#{name}"]).map do |receiver, read|
    body = "#{receiver}&.to_s and return 0; #{read}"
    [body, "class Q; attr_reader :#{name}; def fill = @#{name} = 1; def get; #{body}; end; end", "Q.new.get"]
  end
end + [
  "y = x; y&.to_s and return 0; x", "y = x; x&.to_s and return 0; y",
  "(y = x)&.to_s and return 0; y", "(y = x)&.to_s and return 0; x",
  "y = x; z = y; z&.to_s and return 0; x", "y = x; z = y; x&.to_s and return 0; z",
  "x&.to_s and return 0; { x: }[:x]",
  "x&.to_s and (case @a when 1 then return 0 else return 1 end); x",
  "x&.to_s and (case @a when 1 then return 0 when 2 then raise else return 1 end); x",
  "y = 2; x&.to_s and return 0; y", "y = x; y&.to_s and return 0; 2"
].map do |body|
  [body, "class Q; def get; x = [1].find { false }; #{body}; end; end", "Q.new.get"]
end
