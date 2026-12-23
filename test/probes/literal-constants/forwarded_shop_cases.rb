# frozen_string_literal: true

# A method that def_delegator makes writes the constant.
SHOP = { "write" => {
  "app/models/forwarded_probe.rb" => "class ForwardedProbe\n  LIMIT = 90\n  def self.limit = LIMIT\nend\n",
  "app/models/forwarder.rb" => <<~SRC
    class Forwarder
      extend Forwardable
      def_delegator "ForwardedProbe", :const_set, :put
      def self.run
        new.put(:LIMIT, :late)
        ForwardedProbe.limit
      end
    end
  SRC
} }.freeze
CASES = [["a delegator", nil, ":late", "ForwardedProbe.limit"]].freeze
