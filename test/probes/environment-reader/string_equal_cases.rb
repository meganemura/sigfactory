# frozen_string_literal: true
# A String whose == gives a number, which the inquirer keeps for test?.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "config/initializers/late.rb" => "class String\n  def ==(other) = eql?(other) ? 3 : false\nend\n", "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      Rails.env = "test"
      Rails.env.test?
    end
  end
RUBY
CASES = [["environment-reader string equal", nil, "3", "LateReader#read"]].freeze
