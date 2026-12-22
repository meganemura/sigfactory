# Asks the pure rule about a string of code that is spelled whole in the
# text but not in one piece, and about values near the edge of a literal.
require "sigfactory/literal_constants"
L = Sigfactory::LiteralConstants
M = "class Hole\n  KEPT = 90\n  def self.kept = KEPT\nend\n"
strings = {
  "control: one piece" => '"Hole.const_set(:KEPT, :late)"',
  "adjacent literals" => '"Hole.const_" "set(:KE" "PT, :late)"',
  "adjacent, on two lines" => "\"Hole.const_\" \\\n  \"set(:KE\" \\\n  \"PT, :late)\"",
  "a line break inside the literal" => "\"Hole.const_\\\nset(:KE\\\nPT, :late)\"",
  "hex escapes" => '"Hole.\x63onst_s\x65t(:K\x45PT, :late)"',
  "unicode escapes" => '"Hole.\u0063onst_s\u0065t(:K\u0045PT, :late)"',
  "octal escapes" => '"Hole.\143onst_set(:K\105PT, :late)"',
  "literal parts interpolated" => '"Hole.const_#{"set"}(:KE#{"PT"}, :late)"',
  "a symbol part interpolated" => '"Hole.const_#{:set}(:KE#{:PT}, :late)"',
  "heredoc" => "<<~CODE\n  Hole.const_set(:KEPT, :late)\nCODE\n",
  "heredoc with a continued line" => "<<~CODE\n  Hole.const_\\\n  set(:KE\\\n  PT, :late)\nCODE\n",
  "percent literal" => '%q(Hole.const_set(:KEPT, :late))',
  "words joined by the text" => '%w[Hole.const_set(:KEPT, :late)].first',
  "a character literal chain" => '"Hole.const_" + ?s + "et(:KE" + ?P + "T, :late)"',
}
strings.each do |label, s|
  [["delegator", "require \"forwardable\"\nclass W; extend Forwardable; def_delegator #{s}, :to_s, :boom; end\nW.new.boom"], ["eval", "eval(#{s})"]].each do |taker, text|
    ok = Prism.parse(text).success?
    r = L.types({ "app/models/hole.rb" => M, "app/models/x.rb" => text }, [], [])
    puts "#{r.key?("Hole::KEPT") ? "KEPT" : "none"}  #{taker}: #{label}#{ok ? "" : " (does not parse)"}"
  end
end
values = %w[1r 1i 2**3 2**-1 7/2 1<<3 10%3 1*1.0 1+1r -1 +1 1-(-1) (1..) (..5) (1..nil) (1..2.5) ("a".."c") (1...3) __LINE__ __FILE__ ?a :"a#{1}" /a/ 1.0r 1e3 0x10 1_000 true&false !true [*X] {**X} "a".freeze "a".dup 1.succ 1.to_s -"a" +"a" [1].freeze.first 1.0+1 1+1.0 "a"*3 "a"+"b" :a.to_proc nil]
values.each do |v|
  r = L.types({ "app/models/other.rb" => "class Other\n  X = [1]\n  VALUE = #{v}\nend\n" }, [], [])
  puts "#{(r["Other::VALUE"] || "-").to_s.ljust(26)} VALUE = #{v}"
end
