# frozen_string_literal: true

require "tmpdir"
require_relative "pilot"

# Two sources agree, but an extra caller can evade a private name check.
class Shop
  def quote = amount("tea")
  def sale = amount("coffee")
  private
  def amount(value) = value
end

raise unless Shop.new.quote == "tea"
raise unless Shop.new.send(%w[am ount].join, 7) == 7

Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/app")
  body = File.read(__FILE__)[/^class Shop\n.*?^end$/m]
  probe = lambda do |source|
    File.write("#{dir}/app/shop.rb", source)
    EntryPilot.new.run(dir, "#{dir}/entry")
    File.read("#{dir}/entry.rbs")
  end
  raise unless probe.call(body).include?("(::String)")
  raise unless probe.call(body.sub('"tea"', "42")).empty?
  raise unless probe.call(body.sub('"tea"', "*items")).empty?
  raise unless probe.call(body.sub("private", "public")).empty?
  raise unless probe.call(body + "\nShop.new.send(:amount, 7)").empty?
  raise unless probe.call(body + "\nShop.new.send(%w[am ount].join, 7)").empty?
  raise unless probe.call(body + "\nclass Other; def amount(x) = x; end").empty?
  raise unless probe.call(body + "\nelsewhere.amount(7)").empty?
end
puts "Shop entry guards passed"
