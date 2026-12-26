# frozen_string_literal: true
# A configuration that the app makes by itself holds no root.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read = Rails::Engine::Configuration.new.root
  end
RUBY
CASES = [["application-paths by_hand", nil, "nil", "LateReader#read"]].freeze
