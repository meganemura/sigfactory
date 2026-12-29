# frozen_string_literal: true

require_relative "reach"

parents = { "Shop" => ["Record"], "Record" => ["ActiveRecord::Base"], "Loop" => ["Loop"] }
rows = []
chains(<<~RUBY) do |pair, producer, sink|
  Shop.where(open: true).first
  Shop.where(open: true).last
  Shop.where.first
  Shop.where(open: true).first(2)
  Shop.where(open: true)&.first
  other.where(open: true).first
  Loop.where(open: true).first
  [1].select { true }.join(",")
  xs.filter_map { |x| x }.first(limit)
  xs.map { |x| x }.any?
  # Shop.where(open: true).first
  "Shop.where(open: true).first"
RUBY
  rows << status(producer, sink, parents) if PAIRS.include?(pair)
end
raise unless rows == %i[conditional_model conditional_model outside unknown unknown unknown unknown outside outside unknown]
puts "Shop classification passed"
