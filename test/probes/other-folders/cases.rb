# frozen_string_literal: true

# The probe writes sources under lib. The extension belongs to the same
# temporary gem, beside lib. Its call also reaches the private method.
CASES = %w[vendor/cache/kit/lib extras].map do |folder|
  path = "#{folder}/price.rb"
  source = <<~RUBY
    class Box
      def start = put("ok")
      def self.read = require_relative "../#{path}"
      private def put(value) = value || 'empty'
    end
  RUBY
  ["a caller in #{folder}", { "box.rb" => source, "../#{path}" => "class Box; def extra = put(7); end" }, "Box.read; Box.new.extra", "Box#put"]
end

CASES.concat([true, false].map do |loads|
  source = <<~RUBY
    class Box
      def start = put("ok")
      def self.read
        Dir.chdir(File.expand_path("..", __dir__)) { #{loads ? 'load "vendor/cache/kit/lib/price.rb"' : 'nil'} }
      end
      private def put(value) = value || 'empty'
    end
  RUBY
  extension = "class Box; def extra = put(7); end"
  ["literal load: #{loads}", { "box.rb" => source, "../vendor/cache/kit/lib/price.rb" => extension },
   loads ? "Box.read; Box.new.extra" : "Box.new.start", "Box#put"]
end)
