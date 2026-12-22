SHOP = {"write" => {
  "app/models/math/probe.rb" => <<~SRC
    module Math
      class Probe
        def self.read = PI
        BEFORE = read
        PI = 90
      end
    end
  SRC
}}.freeze
CASES = [
  ["early",nil,"Math::PI","Math::Probe.read"],
  ["after",nil,"90","Math::Probe.read"]
].freeze
