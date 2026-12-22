# `fixed?` has one def in the app, and the class that reads calls another
# object with it: the reader the test speaks of is not the reader after it.
#
#   GEM_PATH=<gems with activesupport> ruby other_owner.rb
require "active_support"
require "active_support/core_ext/module/delegation"
class Hat
  attr_reader :fixed_at
  def initialize(at) = @fixed_at = at
  def fixed? = !fixed_at.nil?
end
class Pin
  attr_reader :fixed_at
  def initialize(hat) = @hat = hat
  delegate_missing_to :@hat
  def read = fixed? && [fixed_at]
end
class Clip
  attr_reader :fixed_at
  def initialize(hat) = @hat = hat
  def respond_to_missing?(name, all = false) = @hat.respond_to?(name) || super
  def method_missing(name, ...) = @hat.public_send(name, ...)
  def read = fixed? && [fixed_at]
end
puts "delegate_missing_to: #{Pin.new(Hat.new(1)).read.inspect}", "method_missing: #{Clip.new(Hat.new(1)).read.inspect}"
