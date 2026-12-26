# frozen_string_literal: true
# A list of the app's own whose include? gives an object with its own `!`:
# scrub_attribute? ends in that `!`.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/odd.rb" => "class Odd\n  def ! = 3\nend\n", "app/models/sieve.rb" => <<~SIEVE } }.freeze
  class Sieve < Rails::HTML::PermitScrubber
    def self.lenient
      sieve = new
      sieve.attributes = Class.new(Array) { def include?(_name) = Odd.new }.new
      sieve.scrub_attribute?("href")
    end
  end
SIEVE
CASES = [["LV super own not", nil, "3", "Sieve.lenient"]].freeze
