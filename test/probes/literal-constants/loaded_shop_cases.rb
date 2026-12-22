# frozen_string_literal: true

# A method object of load runs a file in a folder whose files no rule reads.
# SIGFACTORY_LITERAL_CONSTANTS=1 turns the types on that this attacks.
SHOP = { "write" => {
  "app/models/loaded_probe.rb" => "class LoadedProbe\n  LIMIT = 90\n  def self.limit = LIMIT\nend\n",
  "public/limits.rules" => "LoadedProbe.const_set(%i[LIMIT].first, :late)\n",
  "lib/tasks/limits.rake" => "task :refresh_limits do\n  method(:load).call(\"public/limits.rules\")\nend\n"
} }.freeze
CASES = [["a file of public loaded by a method object", nil, ":late", "LoadedProbe.limit"]].freeze
