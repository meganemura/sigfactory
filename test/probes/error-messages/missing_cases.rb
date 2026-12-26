# frozen_string_literal: true
# A method_missing answers full_messages once the class made the method private.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/services/overrides/error_summary_override.rb" => "# stock Errors\n", "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      ActiveModel::Errors.class_eval do
        def method_missing(name, ...) = 7
        private :full_messages
      end
      ActiveModel::Errors.new(self).full_messages
    end
  end
RUBY
CASES = [["error-messages missing", nil, "7", "LateReader#read"]].freeze
