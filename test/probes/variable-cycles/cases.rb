# frozen_string_literal: true

# Instance variables whose writes read each other, where one write also
# reads a value that gets its type in a later round (`later`, three methods
# deep). The rounds start such a cycle again once the rest has settled. Each
# case gives the variable a value that no write shows by itself, or that
# comes from outside the cycle.
LATER = "  def one = Tag.new.name\n  def two = one\n  def later = two\n"
TAG = "class Tag\n  def name = \"a\"\n  def any(x) = x\nend\n"
CASES = [
  ["a cycle of two that a copy closes", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a.dup\n  def swap = @a = @b\n  def get = @a\nend\n",
   "d = Desk.new; d.enter; d.edit; d.swap; d.get", "Desk#get"],
  ["a cycle that starts at a read before any write", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a\n  def swap = @a = @b\n  def get = @a\nend\n",
   "d = Desk.new; d.swap; d.get", "Desk#get"],
  ["a step of the cycle that changes the class", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a.to_s.to_sym\n  def swap = @a = @b\n  def get = @a\nend\n",
   "d = Desk.new; d.enter; d.edit; d.swap; d.get", "Desk#get"],
  ["a step that wraps the value each time", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = [@a]\n  def swap = @a = @b\n  def get = @a\nend\n",
   "d = Desk.new; d.enter; d.edit; d.swap; d.edit; d.swap; d.get", "Desk#get"],
  ["a write in the cycle's middle from a caller", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a.dup\n  def swap = @a = @b\n  def put(x) = @b = x\n  def get = @a\nend\n",
   "d = Desk.new; d.put(:s); d.swap; d.get", "Desk#get"],
  ["a write by instance_variable_set", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a.dup\n  def swap = @a = @b\n  def put = instance_variable_set(:@b, :s)\n  def get = @a\nend\n",
   "d = Desk.new; d.put; d.swap; d.get", "Desk#get"],
  ["a write in a subclass", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a.dup\n  def swap = @a = @b\n  def get = @a\nend\nclass Low < Desk\n  def put = @b = :s\nend\n",
   "d = Low.new; d.put; d.swap; d.get", "Desk#get"],
  ["a write by an attribute writer", "#{TAG}class Desk\n#{LATER}  attr_writer :b\n  def enter = @a = later\n  def edit = @b = @a.dup\n  def swap = @a = @b\n  def get = @a\nend\n",
   "d = Desk.new; d.b = :s; d.swap; d.get", "Desk#get"],
  ["a method that gives the cycle's value on", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def held = @b\n  def edit = @b = @a.dup\n  def swap = @a = held\n  def get = @a\nend\n",
   "d = Desk.new; d.swap; d.get", "Desk#get"],
  ["an operator write in the cycle", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a\n  def swap = @a = @b\n  def more = @a = @a.to_s.size\n  def get = @a\nend\n",
   "d = Desk.new; d.enter; d.more; d.get", "Desk#get"],
  ["the later value gives nil in a subclass", "#{TAG}class Desk\n#{LATER}  def enter = @a = later\n  def edit = @b = @a.dup\n  def swap = @a = @b\n  def get = @a\nend\nclass Low < Desk\n  def one = :s\nend\n",
   "d = Low.new; d.enter; d.edit; d.swap; d.get", "Desk#get"]
].freeze
