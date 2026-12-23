# frozen_string_literal: true

# The values behind helpers_shop_cases.rb and scrub_shop_cases.rb: what Rails
# gives once each late line has run. Run it with bin/rails runner in an app.

module Fresh
  def badge = "new"
end

module Loud
  def badge = 5
end

def board
  Class.new(ActionController::Base) do
    helper Fresh
    def badge = 5
    def one = helpers.badge
    def self.louder = helper(Loud)
    def self.louder_by_block = helper { def badge = 5 }
    def self.louder_by_method = helper_method(:badge)
    def show = self.class.instance_exec { helper Loud }
  end
end

{
  "helper in a class method" => ->(c) { c.louder },
  "helper with a block in a class method" => ->(c) { c.louder_by_block },
  "helper in class_eval" => ->(c) { c.class_eval { helper Loud } },
  "helper from an action" => ->(c) { c.new.show },
  "helper_method in a class method" => ->(c) { c.louder_by_method },
  "helper_method in class_eval" => ->(c) { c.class_eval { helper_method :badge } },
  "helper_method on the class" => ->(c) { c.helper_method(:badge) },
  "helper_method by a spelled send" => ->(c) { c.send(:helper_method, :badge) }
}.each do |name, late|
  controller = board
  before = controller.new.one
  late.call(controller)
  puts "#{name}: #{before.inspect}, then #{controller.new.one.inspect}"
end

low = Class.new(board) { helper Loud }
puts "helper in a class made in code: #{low.new.one.inspect}"
attr = board
attr.class_eval { attr_accessor :badge }
attr.helper_attr(:badge)
puts "helper_attr in a class method: #{attr.new.one.inspect}"

class Odd
  def ! = 3
end

class List < Array
  def include?(_) = Odd.new
end

one = Rails::HTML::PermitScrubber.new
one.attributes = List.new
puts "a list of the app: #{one.send(:scrub_attribute?, "href").inspect}"
one.attributes = %w[href]
TrueClass.define_method(:!) { 3 }
puts "an own ! on true: #{one.send(:scrub_attribute?, "href").inspect}"
