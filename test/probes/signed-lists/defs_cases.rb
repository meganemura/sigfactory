# frozen_string_literal: true

# A list that a hand-written signature types, changed under one name and read
# by the method that gives it. The list belongs to an object, and one def changes it while another reads it.
FILES = { "src.rb" => "class Src\n  def initialize = @l = [1]\n  def items = @l\nend\n", "sig/src.rbs" => "class Src\n  def items: () -> ::Array[::Integer]\nend\n" }.freeze
C = { "name" => "l = o.items; l << 'x'", "name, nil" => "l = o.items; l << 'x'; nil", "no name" => "o.items << 'x'", "no name, nil" => "o.items << 'x'; nil", "push" => "l = o.items; l.push('x'); nil", "wrap" => "w = [o]; w.first.items << 'x'; nil", "wrap, name" => "w = [o]; l = w.first.items; l << 'x'; nil" }
H = { "param" => ["def go = (o = Src.new; fill(o); o.items.last)\n  private def fill(o) = (%s)", "Q.new.go", nil], "public" => ["def go = (o = Src.new; fill(o); o.items.last)\n  def fill(o) = (%s)", "Q.new.go", nil], "ivar" => ["def initialize = @s = Src.new\n  def go = (fill; @s.items.last)\n  def fill = (o = @s; %s)", "Q.new.go", nil], "other class" => ["def go = (o = Src.new; P.new.fill(o); o.items.last)", "Q.new.go", "class P\n  def fill(o) = (%s)\nend\n"], "same def" => ["def go = (o = Src.new; %s; o.items.last)", "Q.new.go", nil] }
CASES = H.flat_map { |h, (d, e, more)| C.map { |c, t| ["#{h} | #{c}", FILES.merge("q.rb" => "require_relative 'src'\n#{more ? format(more, t) : ""}class Q\n  #{d.include?("%s") ? format(d, t) : d}\nend\n"), e, "Q#go"] } }.freeze
