# frozen_string_literal: true

# Reads of a constant the app writes with a literal, where the read finds
# another value: a class around it before the assignment ran, a later
# assignment in the module around the reader, the parent after a removal, a
# stub of a test, a freeze that a refinement replaces.
# SIGFACTORY_LITERAL_CONSTANTS=1 turns the types on that these attack.
# The values are what the booted shop gives after eager loading.
SHOP = { "write" => {
  "app/models/math/probe.rb" => <<~SRC,
    module Math
      class Probe
        def self.read = PI
        BEFORE = read
        PI = 90
      end
    end
  SRC
  "app/models/owner_probe.rb" => "class OwnerProbe\n  LIMIT = 90\n  DAYS_KEPT = 90\n  STUBBED = 90\n  KEPT_WORDS = %w[a b]\nend\n",
  "app/models/scope_probe.rb" => <<~SRC,
    module ScopeProbe
      class Reader < OwnerProbe
        def self.limit = LIMIT
        def self.explicit = OwnerProbe::LIMIT
        def self.plain = DAYS_KEPT
        def self.stubbed = STUBBED
        def self.words = KEPT_WORDS
      end
      BEFORE = Reader.limit
      LIMIT = :shadow
    end
  SRC
  "app/models/dropped_probe.rb" => <<~SRC,
    class DroppedProbe
      GONE = "parent"
      class Kid < DroppedProbe
        GONE = 90
        def self.gone = GONE
        def self.drop = remove_const(:GONE)
      end
    end
  SRC
  "app/models/refined_probe.rb" => "module RefinedProbe\n  refine Array do\n    def freeze = 7\n  end\nend\n",
  "app/models/refined_use.rb" => "module RefinedUse\n  using RefinedProbe\n  LIST = [\"x\"].freeze\n  def self.list = LIST\nend\n",
  "spec/owner_probe_spec.rb" => <<~SRC
    RSpec.describe OwnerProbe do
      it "reads the stub" do
        stub_const("OwnerProbe::STUBBED", :stub)
        expect(ScopeProbe::Reader.stubbed).to eq(:stub)
      end
    end
  SRC
} }.freeze
CASES = [
  ["a constant around, before the assignment", nil, "3.141592653589793", "Math::Probe.read"],
  ["the constant itself, after", nil, "90", "Math::Probe.read"],
  ["the parent's, before a shadow", nil, "90", "ScopeProbe::Reader.limit"],
  ["the shadow", nil, ":shadow", "ScopeProbe::Reader.limit"],
  ["the parent's after a removal", nil, '"parent"', "DroppedProbe::Kid.gone"],
  ["a stub of a test", nil, ":stub", "ScopeProbe::Reader.stubbed"],
  ["a refined freeze", nil, "7", "RefinedUse.list"],
  ["control", nil, "90", "ScopeProbe::Reader.plain"],
  ["control of a list", nil, '["a", "b"]', "ScopeProbe::Reader.words"]
].freeze
