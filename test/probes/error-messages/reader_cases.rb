SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/services/overrides/error_summary_override.rb" => "# stock Errors\n",
    "app/models/message_reader.rb" => <<~RUBY
      class MessageReader
        def map = 7
        def deep_dup = self
        def read
          collection = ActiveModel::Errors.new(self)
          owner = self
          collection.define_singleton_method(:errors) { owner }
          collection.dup.full_messages
        end
      end
    RUBY
  }
}.freeze
CASES = [["replacement errors reader", nil, "7", "MessageReader#read"]].freeze
