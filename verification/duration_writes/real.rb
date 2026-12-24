# Prints what Ruby gives for each form of s/, in a booted shop:
#   BUNDLE_GEMFILE= bin/rails runner real.rb FOLDER
require "timeout"
Dir["#{ENV.fetch("FORMS")}/*_shop_cases.rb"].sort.each_with_index do |file, at|
  load file
  text = SHOP["write"].values.first
  space = Object.const_set("Space#{at}", Module.new)
  value = begin
    space.module_eval(text)
    space::Odd.new.odd
  rescue Exception => e
    e
  end
  shown = ActiveSupport::Duration === value ? "Duration" : value.class.to_s
  puts "#{File.basename(file, "_shop_cases.rb")} => #{shown} #{value.inspect[0, 90]}"
end
