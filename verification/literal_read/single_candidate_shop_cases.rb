SHOP = {"write" => {
  "sig/experiment.rbs" => "class SingleProbe\n EDIT_MINS: ::Integer\nend\n",
  "app/models/single_probe.rb" => <<~SRC
    class SingleProbe
      def self.const_missing(name)
        return :early if name == :EDIT_MINS
        super
      end
      def self.minutes = EDIT_MINS
      BEFORE = minutes
      EDIT_MINS = 90
    end
  SRC
}}.freeze
CASES = [
  ["before", nil, ":early", "SingleProbe.minutes"],
  ["after", nil, "90", "SingleProbe.minutes"]
].freeze
