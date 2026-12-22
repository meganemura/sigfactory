# frozen_string_literal: true

# A copy of a frozen constant holds what the code adds to it. The constant
# keeps its class and says nothing of its elements.
# SIGFACTORY_LITERAL_CONSTANTS=1 turns the types on that these attack.
SHOP = { "write" => { "app/models/copied_probe.rb" => <<~SRC } }.freeze
  class CopiedProbe
    CRATE_KINDS = %i[id name].freeze
    CRATE_DEFAULTS = { page: 1 }.freeze
    def self.kinds
      list = CRATE_KINDS.dup
      list << "total"
      list
    end
    def self.last_kind = kinds.last
    def self.defaults
      options = CRATE_DEFAULTS.dup
      options[:sort] = "name"
      options
    end
    def self.frozen_kinds = CRATE_KINDS
    def self.run = [kinds, last_kind, defaults, frozen_kinds]
  end
SRC
CASES = [
  ["a copy that grew", nil, '[:id, :name, "total"]', "CopiedProbe.kinds"],
  ["its last element", nil, '"total"', "CopiedProbe.last_kind"],
  ["a hash that grew", nil, '{ page: 1, sort: "name" }', "CopiedProbe.defaults"],
  ["control", nil, "%i[id name]", "CopiedProbe.frozen_kinds"]
].freeze
