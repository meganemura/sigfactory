# frozen_string_literal: true

# A nil receiver skips the middle term as well as the conditional exit.
CASES = ["x", "@x"].flat_map do |name|
  ["1", "0", name, "#{name}.size", "true", "false", "nil"].product(
    ["return 4 if true", "raise if true", "return 4 unless false", "raise unless false"]
  ).map do |middle, stop|
    guard = "#{name}&.size and #{middle} and (#{stop})"
    [guard, "class Q; def get; #{name} = ['paper'].find { false }; #{guard}; #{name}; end; end", "Q.new.get"]
  end
end + [
  ["unrelated", "class Q; def get; x = ['paper'].find { false }; x&.size and 1 and (return 4 if true); 7; end; end", "Q.new.get"],
  ["no exit", "class Q; def get; x = ['paper'].find { false }; x&.size and 1 and (4 if true); x; end; end", "Q.new.get"]
]
