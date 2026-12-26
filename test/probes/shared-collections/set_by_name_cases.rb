# frozen_string_literal: true

# instance_variable_set gives back the collection that it stores, which a
# call may then change through the variable.
MADE = { "a local" => "r = [1]; r", "then" => "1.then { [1] }", "tap" => "[1].tap { }", "a branch" => "x ? [1] : [2]", "a hash in then" => "1.then { { a: 1 } }", "a rescue" => "begin; [1]; rescue; [2]; end" }.freeze
KEEPS = {
  "set, get" => ["instance_variable_set(:@kept, row)", "instance_variable_get(:@kept)"],
  "set by a string" => ["instance_variable_set(\"@kept\", row)", "instance_variable_get(\"@kept\")"],
  "set, read" => ["instance_variable_set(:@kept, row)", "@kept"],
  "written, get" => ["(@kept = row)", "instance_variable_get(:@kept)"],
  "on self" => ["self.instance_variable_set(:@kept, row)", "self.instance_variable_get(:@kept)"],
  "get later" => ["(instance_variable_set(:@kept, row); instance_variable_get(:@kept))", "instance_variable_get(:@kept)"],
  "sent" => ["send(:instance_variable_set, :@kept, row)", "send(:instance_variable_get, :@kept)"]
}.freeze
CASES = MADE.flat_map do |made, body|
  KEEPS.map do |kept, (set, get)|
    change = made.include?("hash") ? "[:b] = \"x\"" : " << \"x\""
    ["#{made}: #{kept}", "class Q\n  def row(x = true)\n    #{body}\n  end\n\n  def run\n    h = #{set}\n    #{get}#{change}\n    h\n  end\nend\n", "Q.new.run", "Q#run"]
  end
end
