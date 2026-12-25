# frozen_string_literal: true

# A def that leaves with a safe call and `and`, whose receiver is read after.
# The checkers take the nil from it there.
head = "class Q\n  def set(n) = @top = (n > 0 ? 1 : nil)\n"
wrote = {
  "to_s and return" => "top&.to_s and return 0\n    top",
  "succ and return" => "top&.succ and return 0\n    top",
  "to_i and return" => "top&.to_i and return 0\n    top",
  "to_s and raise" => "top&.to_s and raise('a')\n    top",
  "succ and raise" => "top&.succ and raise('a')\n    top",
  "to_s && chain and return" => "top&.to_s && true and return 0\n    top",
  "true and to_s and return" => "true && top&.to_s and return 0\n    top",
  "chain succ.succ" => "top&.succ&.succ and return 0\n    top",
  "to_s.empty?" => "top&.to_s&.empty? and return 0\n    top",
  "return if succ" => "return 0 if top&.succ\n    top",
  "return if to_s && other" => "return 0 if (top&.to_s && true)\n    top",
  "not or return" => "!top&.to_s or return 0\n    top",
  "nil? or return" => "top&.to_s.nil? or return 0\n    top",
  "next in a block" => "[1].each { top&.succ and next }\n    top",
  "in a block" => "[1].map { top&.succ and next; top }.first",
  "unless ||" => "return 0 unless top&.succ.nil? || top.nil?\n    top",
  "write and return" => "a = top&.succ and return 0\n    top",
  "and return, the value" => "a = top&.succ\n    a and return 0\n    top",
  "with an argument" => "top&.+(1) and return 0\n    top",
  "then" => "top&.succ && (return 0)\n    top",
  "a block" => "top&.then { 1 } and return 0\n    top",
  "a case" => "case when top&.succ then return 0 end\n    top",
  "a loop" => "while top&.succ do return 0 end\n    top",
  "in a loop, read before" => "[1, 2].each { |n| return top if n > 1; top&.succ and next }\n    0",
  "the call's own receiver" => "@top&.succ and return 0\n    @top",
  "a call after the safe one" => "top&.succ&.succ.zero? and return 0\n    top",
  "in parentheses" => "(top&.succ) && (return 0)\n    top",
  "control: a plain call" => "top.to_s.size > 9 and return 0\n    top",
  "control: not read after" => "top&.succ and return 0\n    7",
  "control: no exit" => "top&.succ and 0\n    top"
}
CASES = wrote.map { |n, l| [n, "#{head}  def got\n    top = @top\n    #{l}\n  end\nend\n", "q = Q.new; q.set(0); q.got", "Q#got"] }
