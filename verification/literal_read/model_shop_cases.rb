SHOP = {"write" => {
  "sig/experiment.rbs" => "class OwnerProbe\n LIMIT: ::Integer\nend\nmodule ScopeProbe\n LIMIT: ::Symbol\nend\n",
  "app/models/owner_probe.rb" => "class OwnerProbe\n LIMIT = 90\nend\n",
  "app/models/scope_probe.rb" => <<~SRC
    module ScopeProbe
      class Reader < OwnerProbe
        def self.limit = LIMIT
        def self.explicit = OwnerProbe::LIMIT
        def self.control = 90
      end
      BEFORE = Reader.limit
      LIMIT = :shadow
    end
  SRC
}}.freeze
CASES = [
  ["before", nil, "90", "ScopeProbe::Reader.limit"],
  ["after", nil, ":shadow", "ScopeProbe::Reader.limit"],
  ["qualified", nil, "90", "ScopeProbe::Reader.explicit"],
  ["scalar", nil, "90", "ScopeProbe::Reader.control"]
].freeze
