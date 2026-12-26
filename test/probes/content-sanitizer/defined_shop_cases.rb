# frozen_string_literal: true

# The app defines the reader again after the boot.
# The values are what the booted shop gave.
SHOP = {
  "write" => {
    "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
    "lib/odd_sanitizer.rb" => "ActionText::ContentHelper.define_singleton_method(:sanitizer) { :odd }\n",
    "app/models/broom.rb" => <<~RUBY
      class Broom
        def kind = ActionText::ContentHelper.sanitizer
        def swept = kind.class.new
      end
    RUBY
  },
  "insert" => [
    ["Steepfile", "  signature \"sig\"\n", "  check \"lib\"\n"],
    ["config/application.rb", "require \"action_cable/engine\"\n", "require \"active_storage/engine\"\nrequire \"action_text/engine\"\n"]
  ]
}.freeze
CASES = [
  ["the sanitizer", nil, ":odd", "Broom#kind"]
].freeze
