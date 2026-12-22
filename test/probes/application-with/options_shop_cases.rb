# frozen_string_literal: true

# with_options hands its keywords on to a bare call of `with`.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    def held = Rails.application
    def run = Rails.with_options(application: 7) { |rails| rails.with { held } }
  end
SRC
CASES = [["with_options", nil, "7", "Holder#held"]].freeze
