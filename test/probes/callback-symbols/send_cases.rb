# The filter symbol names a dispatched action. It cannot pass an
# argument to a private method of another object with the same name.
SHOP = {
  "write" => {
    # Keep the fixture free of opaque method generators and prepends.
    "app/models/coupon.rb" => "class Coupon < ApplicationRecord; end",
    "app/models/customer.rb" => "class Customer < ApplicationRecord; end",
    "app/models/line_item.rb" => "class LineItem < ApplicationRecord; end",
    "app/models/order.rb" => "class Order < ApplicationRecord; end",
    "app/services/overrides/blank_errors_override.rb" => "module Overrides; module BlankErrorsOverride; end; end",
    "sig/rails.rbs" => File.read(File.expand_path("../../support/rails.rbs", __dir__)),
    "app/controllers/parcels_controller.rb" => <<~RUBY,
      class ParcelsController < ActionController::Base
        before_action :prepare, only: [:stamp]
        before_action :load_card, except: [:sort_card]
        before_action :check, only: [:pack]
        def stamp = nil
        def pack = nil
        def check = nil
        def sort_card = nil
        private
        def prepare = nil
        def load_card = nil
      end
    RUBY
    "app/models/card.rb" => <<~RUBY
      class Card
        def label = stamp("west")
        def rank = sort_card(2)
        def box = pack("east")
        def check_label = check("north")
        private
        def check(note) = note
        def pack(value) = value
        def stamp(text) = text
        def sort_card(number) = number
      end
      class Courier
        def deliver(card, key)
          card.send(key, 1)
          card.send(key, *[2])
          card.send(key, **{size: 3})
          card.method(key).call(4)
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["Computed send", nil, "1", "Card#pack"],
  ["Computed send with splat", nil, "2", "Card#pack"],
  ["Computed send with keywords", nil, "{size: 3}", "Card#pack"],
  ["Computed method object", nil, "4", "Card#pack"]
].freeze
