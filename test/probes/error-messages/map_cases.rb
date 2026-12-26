SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/services/overrides/error_summary_override.rb" => "# stock Errors\n",
    "app/models/message_reader.rb" => <<~RUBY
      class MessageReader
        def read
          collection = ActiveModel::Errors.new(self)
          collection.objects.define_singleton_method(:map) { 7 }
          collection.full_messages
        end
      end
    RUBY
  }
}.freeze
CASES = [["replacement map", nil, "7", "MessageReader#read"]].freeze
