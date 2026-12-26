# frozen_string_literal: true

# const_missing answers the read that runs before the assignment.
SHOP = { "write" => {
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
} }.freeze
CASES = [["before the assignment", nil, ":early", "SingleProbe.minutes"], ["after", nil, "90", "SingleProbe.minutes"]].freeze
