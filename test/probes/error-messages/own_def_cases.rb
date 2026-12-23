# frozen_string_literal: true
# One object gets a full_messages of its own, by a def on it.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/services/overrides/error_summary_override.rb" => "# stock Errors\n", "app/models/late_reader.rb" => <<~RUBY } }.freeze
  class LateReader
    def read
      errors = ActiveModel::Errors.new(self)
      def errors.full_messages = 7
      errors.full_messages
    end
  end
RUBY
CASES = [["error-messages own_def", nil, "7", "LateReader#read"]].freeze
