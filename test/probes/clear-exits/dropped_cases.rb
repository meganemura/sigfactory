# frozen_string_literal: true

# A write in a branch that never comes to its end, in a body with a rescue:
# the checker leaves the branch out of what the local holds in the rescue.
# A name that starts with "right" is a control that keeps its type.
odd = ->(body, more = "") { ["class Desk\n  def initialize(on) = @on = on\n  def pick\n    x = 1\n#{body}    2\n  end\n#{more}end\n", "Desk.new(true).pick", "Desk#pick"] }
tail = "    rescue RuntimeError\n      return x\n    end\n"
CASES = {
  "a raise in an if" => odd.("    begin\n      if @on\n        x = \"s\"\n        raise\n      end\n#{tail}"),
  "a raise in an unless" => odd.("    begin\n      unless @on.nil?\n        x = \"s\"\n        raise\n      end\n#{tail}"),
  "a raise in an else" => odd.("    begin\n      if @on.nil?\n        1\n      else\n        x = \"s\"\n        raise\n      end\n#{tail}"),
  "a raise in a case" => odd.("    begin\n      case @on\n      when true\n        x = \"s\"\n        raise\n      end\n#{tail}"),
  "a raise in a case with in" => odd.("    begin\n      case @on\n      in true\n        x = \"s\"\n        raise\n      end\n#{tail}"),
  "a raise after and" => odd.("    begin\n      @on && (x = \"s\"; raise)\n#{tail}"),
  "a raise after or" => odd.("    begin\n      @on.nil? || (x = \"s\"; raise)\n#{tail}"),
  "a raise in a ternary" => odd.("    begin\n      @on ? (x = \"s\"; raise) : 1\n#{tail}"),
  "a fail" => odd.("    begin\n      if @on\n        x = \"s\"\n        fail\n      end\n#{tail}"),
  "a method that raises" => odd.("    begin\n      if @on\n        x = \"s\"\n        stop!\n      end\n#{tail}", "  private def stop! = raise\n"),
  "a method that raises, in the value" => odd.("    begin\n      if @on\n        x = \"s\"\n        x = stop!\n      end\n#{tail}", "  private def stop! = raise\n"),
  "a raise in a branch of a branch" => odd.("    begin\n      if @on\n        x = \"s\"\n        if @on\n          raise\n        end\n      end\n#{tail}"),
  "a write by a multiple write" => odd.("    begin\n      if @on\n        x, y = \"s\", 1\n        raise\n      end\n#{tail}"),
  "a write by ||=" => ["class Desk\n  def initialize(on) = @on = on\n  def pick\n    x = nil\n    begin\n      if @on\n        x ||= \"s\"\n        raise\n      end\n#{tail}    2\n  end\nend\n", "Desk.new(true).pick", "Desk#pick"],
  "a rescue inside" => odd.("    begin\n      begin\n        x = \"s\"\n        raise\n      rescue ArgumentError\n        x = 1\n      end\n#{tail}"),
  "a rescue of the def" => ["class Desk\n  def initialize(on) = @on = on\n  def pick\n    x = 1\n    if @on\n      x = \"s\"\n      raise\n    end\n    2\n  rescue RuntimeError\n    x\n  end\nend\n", "Desk.new(true).pick", "Desk#pick"],
  "a rescue at the end of the line" => ["class Desk\n  def initialize(on) = @on = on\n  def pick\n    x = 1\n    (@on ? (x = \"s\"; raise) : 1) rescue x\n  end\nend\n", "Desk.new(true).pick", "Desk#pick"],
  "a read after the rescue" => odd.("    begin\n      if @on\n        x = \"s\"\n        raise\n      end\n    rescue RuntimeError\n      nil\n    end\n    return x if @on\n"),
  "a value kept in a variable" => ["class Desk\n  attr_reader :kept\n  def initialize(on) = @on = on\n  def pick\n    x = 1\n    begin\n      if @on\n        x = \"s\"\n        raise\n      end\n    rescue RuntimeError\n      @kept = x\n    end\n    self\n  end\nend\n", "Desk.new(true).pick.kept", "Desk#kept"],
  "a value handed on" => ["class Desk\n  def initialize(on) = @on = on\n  def pick\n    x = 1\n    begin\n      if @on\n        x = \"s\"\n        raise\n      end\n    rescue RuntimeError\n      return held(x)\n    end\n    2\n  end\n  private def held(one) = one\nend\n", "Desk.new(true).pick", "Desk#held(one)"],
  "right, no write in the branch" => odd.("    begin\n      raise if @on\n#{tail}"),
  "right, a write of the same type" => ["class Desk\n  def initialize(on) = @on = on\n  def pick\n    x = 1\n    begin\n      if @on\n        x = 3\n        raise\n      end\n#{tail}    2\n  end\nend\n", "Desk.new(true).pick", "Desk#pick"]
}.map { |name, (text, value, target)| [name, text, value, target] }
