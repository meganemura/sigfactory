# frozen_string_literal: true

# A loader of data makes an object of a class that no text spells.
SHOP = {
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  def stow(item) = @kept = item\nend\n",
    "app/models/finder.rb" => "class Finder\n  ORDER = [:stow, :odd].freeze\n  def plain = Parcel.new.stow(1)\n  def go(bytes) = Marshal.load(bytes).public_send(*ORDER)\nend\n"
  }
}.freeze
CASES = [["an object made of data", nil, ":odd", "Parcel#stow(item)"]].freeze
