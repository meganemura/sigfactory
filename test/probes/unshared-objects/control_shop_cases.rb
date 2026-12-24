# frozen_string_literal: true

# The control: nothing finds the class but by its name.
SHOP = {
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  def stow(item) = @kept = item\nend\n",
    "app/models/finder.rb" => "class Finder\n  def plain = Parcel.new.stow(1)\nend\n"
  }
}.freeze
CASES = [["only the calls in sight", nil, "1", "Parcel#stow(item)"]].freeze
