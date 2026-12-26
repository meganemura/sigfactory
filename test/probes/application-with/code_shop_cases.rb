# frozen_string_literal: true

# The call stands in a string that is run as Ruby.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    def held = Rails.application
    def run = Rails.instance_eval("with(application: 7) { Holder.new.held }")
  end
SRC
CASES = [["a string of code", nil, "7", "Holder#held"]].freeze
