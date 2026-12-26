# frozen_string_literal: true

# The module that holds the reader is mixed into a class made in place, and a
# class of the app has methods of the module's names. Neither stands ahead of
# the module's own reader or below the class.
# The values are what the booted shop gave.
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "lib/allowed_words.rb" => <<~RUBY,
      class AllowedWords
        def list = Class.new.include(ActionText::ContentHelper).new.sanitizer_allowed_tags
      end
    RUBY
    "app/models/broom.rb" => <<~RUBY
      class Broom
        def kind = ActionText::ContentHelper.sanitizer
        def sanitizer = kind.class.new
        def allowed_tags = "a"
      end
    RUBY
  },
  "insert" => [
    ["Steepfile", "  signature \"sig\"\n", "  check \"lib\"\n"],
    ["config/application.rb", "require \"action_cable/engine\"\n", "require \"active_storage/engine\"\nrequire \"action_text/engine\"\n"]
  ]
}.freeze
CASES = [
  ["the module's own reader", nil, "Instance[%w[Rails::HTML5::SafeListSanitizer Rails::HTML::Sanitizer Object]]", "Broom#kind"],
  ["a method of the reader's name", nil, "Instance[%w[Rails::HTML5::SafeListSanitizer Rails::HTML::Sanitizer Object]]", "Broom#sanitizer"],
  ["a method of another name of the module", nil, "\"a\"", "Broom#allowed_tags"]
].freeze
