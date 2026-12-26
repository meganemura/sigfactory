# frozen_string_literal: true
# A method of String on the class of the environment.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      ActiveSupport::StringInquirer.class_eval { def upcase = 7 }
      Rails.env.upcase
    end
  end
RUBY
CASES = [["environment-reader library_module", nil, "7", "LateReader#read"]].freeze
