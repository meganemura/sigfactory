# frozen_string_literal: true

# A YAML file that Rails runs as a template writes the constant.
# SIGFACTORY_LITERAL_CONSTANTS=1 turns the types on that this attacks.
SHOP = { "write" => {
  "app/models/config_probe.rb" => <<~SRC,
    class ConfigProbe
      LIMIT = 90
      def self.limit = LIMIT
      def self.run
        Rails.application.config_for(:limits)
        limit
      end
    end
  SRC
  "config/limits.yml" => "<% ConfigProbe::LIMIT = :late %>\nshared:\n  a: 1\n"
} }.freeze
CASES = [["a template in config/", nil, ":late", "ConfigProbe.limit"]].freeze
