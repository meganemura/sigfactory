# frozen_string_literal: true
# The class of the environment gets a new of its own, and no text names it.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      Rails.env.class.define_singleton_method(:new) { |_| 3 }
      Rails.env = "x"
      Rails.env
    end
  end
RUBY
CASES = [["environment-reader class new", nil, "3", "LateReader#read"]].freeze
