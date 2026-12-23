# A method whose hash loses its keys, where another value may come. Each target but the control must stay untyped
# or hold the value. Run: bin/probe --env SIGFACTORY_LOST_KEYS=1 own_cases.rb
ROW = "{ a: 1 }.merge(b: \"x\")"
KEPT = "class Kept\n  def row_kept = #{ROW}\nend\n"
desk = ->(body, more = "") { "class Desk\n  #{body}\nend\n#{more}\n#{KEPT}" }
row = "def row_held = #{ROW}"
CASES = [
  ["control", desk[row], "Desk.new.row_held", "Desk#row_held"],
  ["override below", desk[row, "class Low < Desk\n  def row_held = :odd\nend"], "Low.new.row_held", "Desk#row_held"],
  ["override below that is unknown", desk[row, "class Low < Desk\n  def row_held = eval(\":odd\")\nend"], "Low.new.row_held", "Desk#row_held"],
  ["override below by super", desk[row, "class Low < Desk\n  def row_held = super && :odd\nend"], "Low.new.row_held", "Desk#row_held"],
  ["override below with a struct member", desk[row, "class Low < Desk\n  attr_reader :row_held\n  def initialize = @row_held = :odd\nend"], "Low.new.row_held", "Desk#row_held"],
  ["module in front", desk["prepend Loud\n  #{row}"].prepend("module Loud\n  def row_held = :odd\nend\n"), "Desk.new.row_held", "Desk#row_held"],
  ["module below", desk[row, "module Loud\n  def row_held = :odd\nend\nclass Low < Desk\n  include Loud\nend"], "Low.new.row_held", "Desk#row_held"],
  ["module of a value", desk[row, "module Loud\n  def row_held = :odd\nend\nclass Turn\n  def self.go(all) = all.each { |one| one.extend(Loud) }\nend"], "Desk.new.tap { Turn.go([_1]) }.row_held", "Desk#row_held"],
  ["module by a hook", desk["def self.inherited(k) = k.include(Loud)\n  #{row}", "class Low < Desk\nend"].prepend("module Loud\n  def row_held = :odd\nend\n"), "Low.new.row_held", "Desk#row_held"],
  ["Class.new", desk[row, "class Turn\n  def self.go = Class.new(Desk) { def row_held = :odd }.new\nend"], "Turn.go.row_held", "Desk#row_held"],
  ["Hash#merge replaced", desk[row, "class Hash\n  def merge(*) = :odd\nend"], ":odd", "Desk#row_held"],
  ["Hash#merge replaced in front", desk[row, "module Loud\n  def merge(*) = :odd\nend\nHash.prepend(Loud)"], ":odd", "Desk#row_held"],
  ["merge on one object", desk["def row_held\n    all = { a: 1 }\n    def all.merge(*) = :odd\n    all.merge(b: 1)\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["a class of the app below Hash", desk["def row_held(all = Loud.new) = all.merge(b: 1)", "class Loud < Hash\n  def merge(*) = :odd\nend"], "Desk.new.row_held", "Desk#row_held"],
  ["local by a binding", desk["def row_held\n    all = #{ROW}\n    binding.local_variable_set(:all, :odd)\n    all\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["local in a block", desk["def row_held\n    all = #{ROW}\n    [1].each { all = :odd }\n    all\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["local in a rescue", desk["def row_held\n    all = #{ROW}\n    raise ArgumentError\n  rescue ArgumentError\n    all = :odd if all\n    all\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["local after break", desk["def row_held\n    all = #{ROW}\n    while all\n      all = :odd\n      break\n    end\n    all\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["next in a block", desk["def row_held = 1.then { |n| next :odd if n == 1; #{ROW} }"], "Desk.new.row_held", "Desk#row_held"],
  ["break in a block", desk["def row_held = 1.then { |n| break :odd if n == 1; #{ROW} }"], "Desk.new.row_held", "Desk#row_held"],
  ["a return in a block", desk["def row_held\n    [1].each { |n| return :odd if n == 1 }\n    #{ROW}\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["an ensure that returns", desk["def row_held\n    #{ROW}\n  ensure\n    return :odd\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["memo another writes", desk["attr_writer :row_kept\n  def row_held = @row_kept ||= #{ROW}"], "Desk.new.tap { _1.row_kept = :odd }.row_held", "Desk#row_held"],
  ["memo written in the text", desk["attr_writer :row_kept\n  def row_held = @row_kept ||= #{ROW}", "class Turn\n  def self.go(desk) = desk.row_kept = :odd\nend"], "Desk.new.tap { Turn.go(_1) }.row_held", "Desk#row_held"],
  ["reader of a hash", desk["attr_accessor :row_held\n  def initialize = @row_held = #{ROW}", "class Turn\n  def self.go(desk) = desk.row_held = :odd\nend"], "Desk.new.tap { Turn.go(_1) }.row_held", "Desk#row_held"],
  ["defined twice", desk[row, "if RUBY_VERSION\n  class Desk\n    def row_held = :odd\n  end\nend"], "Desk.new.row_held", "Desk#row_held"],
  ["alias over it", desk["#{row}\n  def other = :odd\n  alias row_held other"], "Desk.new.row_held", "Desk#row_held"],
  ["the copy of a replaced def", desk["#{row}\n  alias row_copy row_held\n  def row_held = :odd"], "Desk.new.row_held", "Desk#row_held"],
  ["class method below", desk["def self.row_held = #{ROW}", "class Low < Desk\n  def self.row_held = :odd\nend"], "Low.row_held", "Desk.row_held"],
  ["class method by extend", desk["def self.row_held = #{ROW}", "module Loud\n  def row_held = :odd\nend\nclass Low < Desk\n  extend Loud\nend"], "Low.row_held", "Desk.row_held"],
  ["private method sent", desk["private #{row}\n  public def go = send(:row_held)", "class Low < Desk\n  private def row_held = :odd\nend"], "Low.new.go", "Desk#row_held"],
  ["nil by a safe call", desk["def row_held(all = nil) = all&.merge(b: 1) || (all ? #{ROW} : nil)"], "Desk.new.row_held", "Desk#row_held"],
  ["nil by a condition", desk["def row_held(all = nil)\n    #{ROW} if all\n  end"], "Desk.new.row_held", "Desk#row_held"],
  ["method_missing after undef", desk["#{row}\n  def method_missing(*) = :odd\n  def respond_to_missing?(*) = true", "class Low < Desk\n  undef_method :row_held\nend"], "Low.new.row_held", "Desk#row_held"],
  ["library override", desk["def to_h = #{ROW}", "class Low < Desk\n  def to_h = :odd\nend"], "Low.new.to_h", "Desk#to_h"],
  ["library override in a struct", "class Desk < Struct.new(:size)\n  def to_h = #{ROW}\nend\nclass Low < Desk\n  def to_h = super.to_a\nend\n#{KEPT}", "Low.new(1).to_h", "Desk#to_h"]
].freeze
