# frozen_string_literal: true

# The symbol itself runs the method, with no call that takes a name.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    def held = Rails.application
    def run = :with.to_proc.call(Rails, application: 7) { held }
  end
SRC
CASES = [["a symbol's to_proc", nil, "7", "Holder#held"]].freeze
