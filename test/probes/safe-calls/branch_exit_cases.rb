# frozen_string_literal: true

# Even when both branches leave, nil skips the entire right hand side.
CASES = ["x", "(x)", "@x", "(@x)"].flat_map do |receiver|
  name = receiver.delete("()")
  ["true ? (return 1) : (return 2)", "false ? raise : (return 2)", "if ready?; return 1; else return 2; end",
   "unless ready?; return 1; else raise; end", "raise 'a' rescue (return 1)", "fail rescue (return 2)",
   "begin raise; rescue; return 3; end", "true ? (return 1) : 2", "false ? 1 : (return 2)", "1 rescue (return 2)",
   "if ready?; return 1; end", "true ? 1 : 2"].map do |tail|
    guard = "#{receiver}&.to_s and (#{tail})"
    [guard, "class Q; def ready? = true; def get; #{name} = [1].find { false }; #{guard}; #{name}; end; end", "Q.new.get"]
  end
end + [
  ["other local", "class Q; def get; x = [1].find { false }; x&.to_s and (raise rescue (return 1)); 3; end; end", "Q.new.get"],
  ["block", "class Q; def get; x = [1].find { false }; [1].each { x&.to_s and (true ? (return 1) : (return 2)) }; x; end; end", "Q.new.get"]
]
