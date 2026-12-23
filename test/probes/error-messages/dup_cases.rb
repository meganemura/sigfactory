SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/services/overrides/error_summary_override.rb" => "# stock Errors\n",
    "app/models/message_reader.rb" => <<~RUBY
      class MessageReader
        def map = 7
        def read
          collection = ActiveModel::Errors.new(self)
          owner = self
          collection.objects.define_singleton_method(:deep_dup) { owner }
          collection.dup.full_messages
        end
      end
    RUBY
  }
}.freeze
CASES = [["replacement deep_dup", nil, "7", "MessageReader#read"]].freeze
