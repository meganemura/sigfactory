# frozen_string_literal: true

# A nil receiver skips the exit. It is still nil when the method reads it again.
CASES = ["x", "(x)", "@x", "(@x)"].flat_map do |receiver|
  name = receiver.delete("()")
  ["and return 0", "&& (return 1)", "and @b = 1 and return 0", "and (false or return 0)",
   "and (true and return 0)", "and raise", "and return 0 if true"].map do |tail|
    guard = "#{receiver}&.to_s #{tail}"
    [guard, "class Q; def get; #{name} = [1].find { false }; #{guard}; #{name}; end; end", "Q.new.get"]
  end
end + [
  *["@x&.size and begin return 0 end", "not((@x&.size and y = 1)) or return 0", "!((@x&.size and y = 1)) || (return 0)"].map do |guard|
    [guard, "class Q; def fill = @x = 1; def get; #{guard}; @x; end; end", "Q.new.get"]
  end,
  ["multiline", "class Q; def get; x = [1].find { false }; x&.to_s(\n) and return 1; x; end; end", "Q.new.get"],
  ["block", "class Q; def get; x = [1].find { false }; [1].each { x&.to_s and return 0 }; x; end; end", "Q.new.get"],
  ["nil guard", "class Q; def get; x = [1].find { true }; return 0 if x.nil?; x; end; end", "Q.new.get"],
  ["other local", "class Q; def get; x = [1].find { false }; y = 2; x&.to_s and return 0; y; end; end", "Q.new.get"],
  ["no exit", "class Q; def get; x = [1].find { false }; x&.to_s and puts; x; end; end", "Q.new.get"]
]
