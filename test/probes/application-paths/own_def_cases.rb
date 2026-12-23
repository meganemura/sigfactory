# frozen_string_literal: true
# Rails gets a root of its own, by a def on it.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      def Rails.root = 7
      Rails.root
    end
  end
RUBY
CASES = [["application-paths own_def", nil, "7", "LateReader#read"]].freeze
