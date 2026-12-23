# frozen_string_literal: true
# A String that answers in? itself, which the inquirer keeps for local?.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "config/initializers/late.rb" => "class String\n  def in?(other) = 3\nend\n", "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      Rails.env = "test"
      Rails.env.local?
    end
  end
RUBY
CASES = [["environment-reader string in", nil, "3", "LateReader#read"]].freeze
