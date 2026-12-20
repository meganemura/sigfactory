# A template can observe the value either side of a call. Both must fit
# the same instance variable type, including after the last helper store.
SHOP = {
  "write" => {
    # The ordinary shop also mixes in a computed module and looks up
    # a constant dynamically. Neither proves an exclusive view mixin.
    "app/services/receipt_link.rb" => "class ReceiptLink; end\n",
    "app/services/rounded_price.rb" => "module RoundedPrice; end\n",
    "app/controllers/parcels_controller.rb" => <<~RUBY,
      class ParcelsController < ActionController::Base
        def show
          @badge = "fresh"
        end
      end
    RUBY
    "app/helpers/badge_helper.rb" => <<~RUBY,
      module BadgeHelper
        def stamp_badge
          @badge = 3
        end
      end
    RUBY
    "app/views/parcels/show.html.erb" => "<%= @badge %><% stamp_badge %><%= @badge %>\n"
  }
}.freeze
CASES = [
  ["Before the helper", nil, '"fresh"', "Sigfactory::Views::ParcelsController@badge"],
  ["After the helper", nil, "3", "Sigfactory::Views::ParcelsController@badge"]
].freeze
