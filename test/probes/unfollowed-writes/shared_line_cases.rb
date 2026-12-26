# frozen_string_literal: true

# A result names its def by the line it starts on. Of two defs on one line,
# only one ends with permitted params, and the other gives what a caller sent.
SHOP = {
  "write" => {
    "app/controllers/parcels_controller.rb" => <<~'RUBY'
      class ParcelsController < ActionController::Base
        def raw(value) = value; def draft = params.require(:order).permit(:note)
        def plain(value) = value
        def alone = params.require(:order).permit(:note)
      end
    RUBY
  }
}.freeze
CASES = [
  ["SL1 the def beside a call shape", nil, "1", "ParcelsController#raw"],
  ["SL2 a def on a line of its own", nil, "1", "ParcelsController#plain"]
].freeze
