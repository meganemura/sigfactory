# frozen_string_literal: true

# A class that a method finds by its name, where a text gives that method as
# a symbol and no call spells it.
SHOP = {
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  def stow(item) = @kept = item\nend\n",
    "app/models/finder.rb" => "class Finder\n  ORDER = [:stow, :odd].freeze\n  def plain = Parcel.new.stow(1)\n  def go = %w[parcel].map(&:classify).map(&:constantize).map { |found| found.new.public_send(*ORDER) }\nend\n"
  }
}.freeze
CASES = [["a lookup by a symbol", nil, ":odd", "Parcel#stow(item)"]].freeze
