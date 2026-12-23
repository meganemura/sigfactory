# frozen_string_literal: true
# A write of the variable in plain sight.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/services/overrides/error_summary_override.rb" => "# stock Errors\n", "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def map = 7
    def read
      errors = ActiveModel::Errors.new(self)
      errors.instance_variable_set(:@errors, self)
      errors.full_messages
    end
  end
RUBY
CASES = [["error-messages variable", nil, "7", "LateReader#read"]].freeze
