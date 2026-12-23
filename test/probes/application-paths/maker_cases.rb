# frozen_string_literal: true
# Pathname makes another object, for the public path.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      def Pathname.new(_) = 7
      Rails.public_path
    end
  end
RUBY
CASES = [["application-paths maker", nil, "7", "LateReader#read"]].freeze
