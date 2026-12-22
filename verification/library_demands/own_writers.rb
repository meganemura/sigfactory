# frozen_string_literal: true

# Models that take an id where Active Record takes a record: what
# `sigfactory check` says of the direct call, and what the call does.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> \
#     ruby verification/library_demands/own_writers.rb APP
#
# APP is written anew from SHOP.
require "fileutils"
require "open3"

FIND = "value.is_a?(Integer) ? Customer.find(value) : value"
WAYS = {
  "Plain" => "",
  "Writer" => "def customer=(value)\n  super(#{FIND})\nend",
  "Concern" => "include FindsCustomer",
  "Prepended" => "prepend FindsCustomer",
  "Assign" => "def assign_attributes(given)\n  value = given[:customer]\n  super(given.merge(customer: #{FIND}))\nend",
  "Start" => "def initialize(given = nil)\n  value = given && given[:customer]\n  given = given.merge(customer: #{FIND}) if value\n  super\nend",
  "Create" => "def self.create!(customer:, **rest)\n  value = customer\n  super(customer: #{FIND}, **rest)\nend"
}.freeze

app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
FileUtils.rm_rf(app)
system("cp", "-a", ENV.fetch("SHOP"), app, exception: true)
# The signatures of an earlier run must not be read for this one's.
FileUtils.rm_rf([File.join(app, "sig/sigfactory"), File.join(app, ".sigfactory")])

File.write(File.join(app, "app/models/concerns/finds_customer.rb"), <<~RUBY)
  module FindsCustomer
    def customer=(value)
      super(#{FIND})
    end
  end
RUBY
WAYS.each do |name, body|
  File.write(File.join(app, "app/models/way_#{name.downcase}.rb"), <<~RUBY)
    class Way#{name} < ApplicationRecord
      self.table_name = "orders"
      attribute :customer_id, Customer::Id.type
      attribute :total, Money::Type.new
      belongs_to :customer
    #{body.gsub(/^(?=.)/, "  ")}
    end
  RUBY
end
callers = WAYS.keys.map { |name| "  def #{name.downcase} = Way#{name}.create!(customer: 1, total: 5)\n" }
File.write(File.join(app, "app/models/way_callers.rb"), "class WayCallers\n#{callers.join}end\n")
File.write(File.join(app, "go.rb"), <<~RUBY)
  load "db/schema.rb"
  Customer.create!(name: "Ann")
  #{WAYS.keys.map(&:downcase).inspect}.each do |name|
    WayCallers.new.public_send(name)
    puts "RAN \#{name} runs"
  rescue StandardError => e
    puts "RAN \#{name} raises \#{e.class}"
  end
RUBY

outside = { "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }
ran = Open3.capture2e(outside, "bin/rails", "runner", "go.rb", chdir: app)[0].scan(/^RAN (\w+) (.*)$/).to_h
FileUtils.rm(File.join(app, "go.rb"))
inside = { "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "BUNDLER_VERSION" => nil, "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp") }
said = %w[rbs check].map do |command|
  Open3.capture2e(inside, "bundle", "exec", "ruby", "-I#{tree}/lib", "#{tree}/exe/sigfactory", command, chdir: app)[0]
end
abort said[0] unless File.exist?(File.join(app, "sig/sigfactory/way_plain.rbs"))
WAYS.keys.each_with_index do |name, at|
  finding = said[1][/^app\/models\/way_callers\.rb:#{at + 2}(?::\d+)?:? (.*)$/, 1]
  puts "#{name.ljust(10)} #{ran.fetch(name.downcase).ljust(48)} #{finding || "no finding"}"
end
