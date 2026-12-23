# frozen_string_literal: true
# An Array whose include? gives a number, which the inquirer keeps for local?.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "config/initializers/late.rb" => "class Array\n  def include?(other) = other.to_s == \"test\" ? 3 : !index(other).nil?\nend\n", "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      Rails.env = "test"
      Rails.env.local?
    end
  end
RUBY
CASES = [["environment-reader array include", nil, "3", "LateReader#read"]].freeze
