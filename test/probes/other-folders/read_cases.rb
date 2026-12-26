# frozen_string_literal: true

# A second caller can supply an integer even though the only caller
# under lib supplies a string.
CASES = ["value || 'empty'", "[value].first", "value.itself"].map do |body|
  text = <<~RUBY
    class Box
      def start = put("ok")
      def self.read = require_relative "../extras/price.rb"
      private def put(value) = #{body}
    end
  RUBY
  ["a caller beside lib with #{body}", { "box.rb" => text, "../extras/price.rb" => "class Box; def extra = put(7); end" }, "Box.read; Box.new.extra", "Box#put"]
end
