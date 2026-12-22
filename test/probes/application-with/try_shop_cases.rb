# frozen_string_literal: true

# `try` takes the name `with` and hands on the keywords. In the booted shop
# Holder.new.run gives 7, and it does so for each file of this folder.
SHOP = { "write" => { "app/models/holder.rb" => <<~SRC } }.freeze
  class Holder
    def held = Rails.application
    def run = Rails.try(:with, application: 7) { held }
  end
SRC
CASES = [["Rails.try(:with)", nil, "7", "Holder#held"]].freeze
