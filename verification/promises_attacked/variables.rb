# frozen_string_literal: true

# What Ruby does with variables and with new objects where the table of Ruby
# forms in verification/promises/README.md gives no form, or one that says
# less. A User is promised everywhere; each line prints the class that came.

User = Class.new
class Guest; end

# `new` with no receiver makes an object of the class that was asked.
class Page
  def self.build(value) = new(value)
  def self.other(page) = page.class.new(1)
  def initialize(_value) = @user = User.new
end
class Vip < Page
  def initialize(user) = puts("build: Vip#initialize got #{user.class}")
end
Vip.build(1)
Page.other(Vip.allocate)

# A memo that is taken away in code that was read.
class Memo
  def initialize = @user = User.new
  def reset = remove_instance_variable(:@user)
  def show = @user.class
end
memo = Memo.new
memo.reset
puts "removed: #{memo.show}"

# What `dup` and `clone` call.
class Copied
  def initialize = @user = User.new
  def initialize_dup(_from) = @user = 1
  def initialize_clone(_from, freeze: nil) = @user = "text"
  def show = @user.class
end
puts "dup: #{Copied.new.dup.show}, clone: #{Copied.new.clone.show}"

# An `ensure` that returns: the raise in front of it is gone.
def ends
  raise "no"
ensure
  return 1
end
puts "ensure: #{ends.class}"
