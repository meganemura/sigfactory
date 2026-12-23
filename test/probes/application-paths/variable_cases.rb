# frozen_string_literal: true
# A write of the configuration's variable in plain sight.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      Rails.application.config.instance_variable_set(:@root, 7)
      Rails.root
    end
  end
RUBY
CASES = [["application-paths variable", nil, "7", "LateReader#read"]].freeze
