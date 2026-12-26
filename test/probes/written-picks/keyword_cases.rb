# frozen_string_literal: true

# ** can add nothing to a list, even after another empty expansion.
CASES = ["**@o", "*nil, **@o", "*[1].take(0), **@o", "*(1...1), **@o", '*"".split(","), **@o',
         "**@o, **@o", "{**@o}", "key: 1, **@o", "1, **@o"].product(%w[first last min max sample]).map do |items, pick|
  body = "[#{items}].#{pick}"
  [body, "class Q; def initialize = @o = {}; def get = #{body}; end", "Q.new.get"]
end + %w[pop shift].map do |pick|
  [pick, "class Q; def initialize = @o = {}; def get = [**@o].#{pick}; end", "Q.new.get"]
end
