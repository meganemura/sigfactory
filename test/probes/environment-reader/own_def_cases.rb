# frozen_string_literal: true
# The environment gets a question of its own, by a def on it.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      env = Rails.env
      def env.test? = 7
      env.test?
    end
  end
RUBY
CASES = [["environment-reader own_def", nil, "7", "LateReader#read"]].freeze
