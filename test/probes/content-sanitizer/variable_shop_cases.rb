  # frozen_string_literal: true

  # The app writes the class variable past the writer.
  # The values are what the booted shop gave.
  SHOP = {
    "write" => {
      "app/models/broom.rb" => <<~RUBY,
      "config/storage.yml" => "local:\n  service: Disk\n  root: tmp\n",
      "lib/odd_sanitizer.rb" => "ActionText::ContentHelper.class_variable_set(:@@sanitizer, :odd)\n"
        class Broom
          def held = ActionText::ContentHelper.sanitizer.class.name.to_s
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
