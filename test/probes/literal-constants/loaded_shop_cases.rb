# frozen_string_literal: true

# A method object of load runs a file that is Ruby by its content alone.
# SIGFACTORY_LITERAL_CONSTANTS=1 turns the types on that this attacks.
SHOP = { "write" => {
  "app/models/loaded_probe.rb" => "class LoadedProbe\n  LIMIT = 90\n  def self.limit = LIMIT\nend\n",
  "config/limits.txt" => "LoadedProbe.constants(false).each { |c| LoadedProbe.const_set(c, :late) }\n",
  "app/models/loader.rb" => <<~SRC
    class Loader
      def self.run
        [Rails.root.join("config/limits.txt").to_s].each(&method(:load))
        LoadedProbe.limit
      end
    end
  SRC
} }.freeze
CASES = [["a file loaded by a method object", nil, ":late", "LoadedProbe.limit"]].freeze
