# frozen_string_literal: true
# A write of the variable that a question reads.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      Rails.env.instance_variable_set(:@test, 7)
      Rails.env.test?
    end
  end
RUBY
CASES = [["environment-reader kept", nil, "7", "LateReader#read"]].freeze
