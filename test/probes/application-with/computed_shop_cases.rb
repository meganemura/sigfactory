# frozen_string_literal: true

# The name comes from a list, and only a call by a computed name runs it.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    NAMES = %w[was with].freeze
    def held = Rails.application
    def run = Rails.public_send(NAMES.last, application: 7) { held }
  end
SRC
CASES = [["a computed name", nil, "7", "Holder#held"]].freeze
