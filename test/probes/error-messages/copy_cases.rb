SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/services/overrides/error_summary_override.rb" => "# stock Errors\n",
    "app/models/message_reader.rb" => <<~RUBY
      class MessageReader
        def errors = self
        def deep_dup = self
        def each = self
        def map = 7

        def read
          collection = ActiveModel::Errors.new(self)
          collection.copy!(self)
          collection.full_messages
        end
      end
    RUBY
  }
}.freeze
CASES = [["replacement collection", nil, "7", "MessageReader#read"]].freeze
