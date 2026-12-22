# Methods that only a file outside the check calls with another value.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/services/badge.rb" => <<~RUBY,
      class Badge
        def self.build = new("a").label
        def initialize(text) = @text = text
        def label = scaled("a") && @text

        private

        def scaled(size) = size
      end
    RUBY
    "app/services/token.rb" => <<~RUBY,
      class Token
        def self.build = new("a").label
        def initialize(text) = @text = text
        def label = scaled("a") && @text

        private

        def scaled(size) = size
      end
    RUBY
    "app/services/mark.rb" => <<~RUBY,
      class Mark
        def self.build = new("a").label
        def initialize(text) = @text = text
        def label = scaled("a") && @text

        private

        def scaled(size) = size
      end
    RUBY
    "app/services/plain.rb" => <<~RUBY,
      class Plain
        def self.build = new("a").label
        def initialize(text) = @text = text
        def label = @text
      end
    RUBY
    "config/initializers/badge.rb" => <<~RUBY,
      Rails.application.config.after_initialize { Badge.new(1).send(:scaled, 1) }
    RUBY
    "lib/tasks/token.rake" => <<~RUBY,
      task(token: :environment) { Token.new(1).send(:scaled, 1) }
    RUBY
    "bin/mark" => <<~RUBY
      #!/usr/bin/env ruby
      require_relative "../config/environment"
      Mark.new(1).send(:scaled, 1)
    RUBY
  }
}.freeze
CASES = %w[Badge Token Mark].flat_map do |name|
  [["#{name}: initialize", nil, "1", "#{name}#label"], ["#{name}: a private method", nil, "1", "#{name}#scaled"]]
end.push(["a class no other file names", nil, "\"a\"", "Plain#label"]).freeze
