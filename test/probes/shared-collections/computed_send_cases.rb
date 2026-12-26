# frozen_string_literal: true

# A send by a name the text does not give, with no further argument, reads no
# variable by name. It may still call a method that hands the list out.
FORMS = {
  "a def that gives it out" => ["name = \"kept_row\"\n    send([name].first) << \"x\"", "  def kept_row = @kept\n"],
  "a private def" => ["name = [\"kept_row\"].first\n    send(name) << \"x\"", "  private def kept_row = @kept\n"],
  "a reader" => ["name = [\"kept\"].first\n    send(name) << \"x\"", "  attr_reader :kept\n"],
  "a private reader" => ["name = [\"kept\"].first\n    send(name) << \"x\"", "  private attr_reader :kept\n"],
  "an alias of a reader" => ["name = [\"held\"].first\n    send(name) << \"x\"", "  attr_reader :kept\n  alias held kept\n"],
  "a def through another" => ["name = [\"far\"].first\n    send(name).push(\"x\")", "  def near = @kept\n  def far = near\n"],
  "a def that changes it" => ["name = [\"spoil\"].first\n    send(name)", "  def spoil = @kept << \"x\"\n"],
  "a name with a part written" => ["part = [\"row\"].first\n    send(\"kept_\#{part}\") << \"x\"", "  def kept_row = @kept\n"],
  "public_send" => ["name = [\"kept_row\"].first\n    public_send(name) << \"x\"", "  def kept_row = @kept\n"],
  "in a loop" => ["[:kept_row].each { |name| send(name) << \"x\" }", "  def kept_row = @kept\n"],
  "handed on" => ["name = [\"kept_row\"].first\n    fill(send(name))", "  def kept_row = @kept\n  def fill(list) = list << \"x\"\n"],
  "kept in a local" => ["name = [\"kept_row\"].first\n    list = send(name)\n    list << \"x\"", "  def kept_row = @kept\n"],
  "with a block" => ["name = [\"tap\"].first\n    send(name) { @kept << \"x\" }", ""],
  "tap" => ["name = [\"itself\"].first\n    send(name).fill_it", "  def fill_it = @kept << \"x\"\n"],
  "a variable by name" => ["name = [\"instance_variable_get\"].first\n    send(name, \"@kept\") << \"x\"", ""],
  "a variable by a splat" => ["given = [\"instance_variable_get\", \"@kept\"]\n    send(*given) << \"x\"", ""],
  "a variable by all that is handed" => ["hand(\"instance_variable_get\", \"@kept\") << \"x\"", "  def hand(...) = send(...)\n"],
  "a variable by a second splat" => ["name = [\"instance_variable_get\"].first\n    given = [\"@kept\"]\n    send(name, *given) << \"x\"", ""],
  "a method object" => ["name = [\"instance_variable_get\"].first\n    method(name).call(\"@kept\") << \"x\"", ""],
  "a method object by a send" => ["name = [\"method\"].first\n    send(name, \"kept_row\").call << \"x\"", "  def kept_row = @kept\n"],
  "a text that is run" => ["name = [\"instance_eval\"].first\n    send(name, \"@kept\") << \"x\"", ""],
  "a binding" => ["name = [\"binding\"].first\n    send(name).eval(\"@kept\") << \"x\"", ""],
  "a list of all methods" => ["kept = public_methods(false).find { _1 == :kept_row }\n    send(kept) << \"x\"", "  def kept_row = @kept\n"]
}.freeze
CASES = FORMS.each_with_index.flat_map do |(name, (change, more)), i|
  k = "Cs#{i}"
  inside = "class #{k}\n  def initialize = @kept = [1]\n  def go\n    #{change}\n  end\n  def last = @kept.last\n#{more}end\n"
  outside = "class #{k}o\n  def initialize = @kept = [1]\n  def last = @kept.last\n#{more}end\nclass #{k}User\n  def go(q)\n    #{change.gsub(/\b(?:public_send|send)\b/, "q.\\0").gsub("method(name)", "q.method(name)")}\n  end\n  def fill(list) = list << \"x\"\nend\n"
  rows = [[name, inside, "q = #{k}.new; q.go; q.last", "#{k}#last"]]
  rows << ["#{name}, from another object", outside, "q = #{k}o.new; #{k}User.new.go(q); q.last", "#{k}o#last"] unless name.match?(/private|loop|block|tap|binding|all that|list of/)
  rows
end.push(
  ["right: a send that leaves it alone", "class CsR\n  def initialize = @kept = [1]\n  def go = %i[one two].map { send(_1) }\n  def one = 1\n  def two = 2\n  def last = @kept.last\nend\n", "q = CsR.new; q.go; q.last", "CsR#last"]
).freeze
