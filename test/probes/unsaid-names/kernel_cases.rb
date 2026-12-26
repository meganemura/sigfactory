# frozen_string_literal: true

# A private method of Kernel that a call on self names, answered by a body of
# the project: a module put ahead, a delegator, the class that includes the
# module, and a class below.
T = "  def get(n = 1) = format(\"%d\", n)\n"
CASES = [
  ["control", "class Q\n#{T}end\n", "Q.new.get"],
  ["prepended", "module Soft\n  def format(*) = :kept\nend\n\nclass Q\n  prepend Soft\n#{T}end\n", "Q.new.get"],
  ["delegated", "require \"forwardable\"\nclass Kept\n  def format(*) = :kept\nend\nclass Q\n  extend Forwardable\n  def initialize = @kept = Kept.new\n  def_delegators :@kept, :format\n#{T}end\n", "Q.new.get"],
  ["the including class", "module M\n#{T}end\nclass Q\n  include M\n  def format(*) = :kept\nend\n", "Q.new.get", "M#get"],
  ["a subclass", "class P\n#{T}end\nclass Q < P\n  def format(*) = :kept\nend\n", "Q.new.get", "P#get"]
].freeze
