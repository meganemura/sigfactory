# frozen_string_literal: true

# A local that a loop writes again, copied to another name. The checkers keep
# the type that a test left the first local with, and carry it through the copy
# into the variable that takes it.
stored = ->(body) { "class Q\n  def initialize = @v = 1\n  def set(n)\n    #{body.gsub("\n", "\n    ")}\n    nil\n  end\n  def got = @v\nend\nclass Go\n  def go = Q.new.set(2)\nend\n" }
LOOP = "while n > 0\n  n -= 1\n  x = :t\nend\n"
START = "x = 1\nreturn if x.nil?\n#{LOOP}"
CASES = {
  "LC1 no copy" => "#{START}@v = x",
  "LC2 a copy" => "#{START}y = x\n@v = y",
  "LC3 a copy of the copy" => "#{START}z = x\ny = z\n@v = y",
  "LC4 through a call" => "#{START}y = x.itself\n@v = y",
  "LC5 an or" => "#{START}y = x || 1\n@v = y",
  "LC6 a ternary" => "#{START}y = n ? x : 2\n@v = y",
  "LC7 a multiple assignment" => "#{START}y, _z = x, 2\n@v = y",
  "LC8 in a block" => "#{START}y = 1\n[1].each { y = x }\n@v = y",
  "LC9 inside the loop" => "x = 1\nreturn if x.nil?\ny = 1\nwhile n > 0\n  n -= 1\n  y = x\n  x = :t\nend\n@v = y",
  "LC10 a block's parameter" => "#{START}[x].each do |y|\n  @v = y\nend",
  "LC11 a numbered parameter" => "#{START}[x].each do\n  @v = _1\nend",
  "LC12 it" => "#{START}[x].each do\n  @v = it\nend",
  "LC13 then" => "#{START}x.then do |y|\n  @v = y\nend",
  "LC14 a pattern" => "#{START}x => y\n@v = y",
  "LC15 a branch of in" => "#{START}case x\nin y\n  @v = y\nend",
  "LC16 for" => "#{START}for y in [x]\n  @v = y\nend",
  "LC17 a test by a class" => "x = 1\nreturn unless x.is_a?(Integer)\n#{LOOP}y = x\n@v = y",
  "LC18 a block for the loop" => "x = 1\nreturn if x.nil?\n[1].each { x = :t }\ny = x\n@v = y",
  "LC19 an argument of a private method" => "#{START}y = x\nkeep(y)",
  "LC20 a block that takes two" => "#{START}[[x, 1]].each do |y, _z|\n  @v = y\nend",
  "LC21 each_with_object" => "#{START}[1].each_with_object(x) do |_a, y|\n  @v = y\nend",
  "LC22 a list of it" => "#{START}ys = [x]\nys.each do |y|\n  @v = y\nend",
  "LC23 control: another local" => "#{START}y = 2\n@v = y"
}.map { |name, body| [name, (body.include?("keep(") ? stored.(body).sub("  def got = @v\n", "  def got = @v\n\n  private\n\n  def keep(one)\n    @v = one\n    nil\n  end\n") : stored.(body)), "q = Q.new; q.set(2); q.got", "Q#got"] }.freeze
