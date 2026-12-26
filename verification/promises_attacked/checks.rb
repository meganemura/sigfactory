# frozen_string_literal: true

# Which checks let a value pass that is no User, and what a value brings with
# it that its class does not say. Each line prints what Ruby does.

User = Class.new
class Guest
  # Promised a User.
  def show(user) = puts("  Guest#show got #{user.class}")
end

# The question that the README asks of one class.
def rubys?(type) = type.method(:===).unbind == Module.instance_method(:===) && Module.instance_method(:===).source_location.nil?

plain = Class.new
own = Class.new { def self.===(_) = true }
below = Class.new(own)
extended = Class.new.extend(Module.new { def ===(_) = true })
aliased = Class.new { class << self; alias_method :===, :equal?; end }
lying = Class.new { def self.===(_) = true; def self.method(name) = Module.instance_method(name).bind(self) }
puts "asked: plain #{rubys?(plain)}, sub #{rubys?(Class.new(User))}, own #{rubys?(own)}, below #{rubys?(below)}, extended #{rubys?(extended)}, aliased #{rubys?(aliased)}, own method #{rubys?(lying)}"

# A refinement in the file.
module Yes
  refine(User.singleton_class) { def ===(_) = true }
end
module Refined
  using Yes
  def self.ask(value) = [User === value, (case value when User then true else false end), (value in User)]
end
puts "refined: #{Refined.ask(1)}, and User is asked: #{rubys?(User)}"

# The name User holds another class when the line runs.
def pass?(value) = User === value
before = pass?(Guest.new)
user = User
Object.send(:remove_const, :User)
User = Guest
puts "constant: #{before} then #{pass?(Guest.new)}, and User is asked: #{rubys?(User)}"
Object.send(:remove_const, :User)
User = user

# An object that takes a module, or a method of its own.
module Loud; end
class Bell
  include Loud
  def show(size) = puts("  Bell#show got #{size.class}")
end
def ring(value)
  raise "not loud" unless Loud === value

  value.show(1)
end
puts "extend:"
ring(Bell.new)
ring(Guest.new.extend(Loud))
guest = Guest.new
def guest.quiet = show(1)
guest.quiet

# A value that leaves early.
def current(text)
  return Integer(text) if text

  User.new
end
puts "return: #{current("1").class}"
