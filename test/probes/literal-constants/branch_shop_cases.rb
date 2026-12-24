# frozen_string_literal: true

# A `new` on a constant that is itself chosen while the app runs: the booted
# app says only what it gave there. In the form of bin/probe.
SHOP = { "write" => {
  "app/models/pause.rb" => "class Pause\n  def long = 1\nend\n", "app/models/rest.rb" => "class Rest\nend\n",
  "app/models/right_card.rb" => "class RightCard\n  WAIT = Pause.new\n  def wait = WAIT\nend\n",
  "app/models/stop.rb" => "class Stop\nend\n",
  "app/models/branch_card.rb" => "class BranchCard\n  Stop = ENV[\"SHOP_REST\"] ? ::Rest : ::Stop\n  HALT = Stop.new\n  def wait = HALT\nend\n"
} }.freeze
CASES = [
  ["a class of the app (right)", nil, "class Pause; end; Pause.new", "RightCard#wait"],

  ["a class chosen by the environment", nil, "class Rest; end; Rest.new", "BranchCard#wait"]
].freeze
