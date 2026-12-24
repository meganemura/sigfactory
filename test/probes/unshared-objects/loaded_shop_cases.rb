# frozen_string_literal: true

# The loader of the app hands a block each class that it loads.
SHOP = {
  "write" => {
    "app/models/parcel.rb" => "class Parcel\n  def stow(item) = @kept = item\nend\n",
    "app/models/finder.rb" => "class Finder\n  ORDER = [:stow, :odd].freeze\n  def plain = Parcel.new.stow(1)\n  def go = plain && FOUND.last.new.public_send(*ORDER)\nend\n",
    "config/initializers/found.rb" => "FOUND = []\nRails.autoloaders.main.on_load { |path, value, _| FOUND << value if path == \"Parcel\" }\n"
  }
}.freeze
CASES = [["a class that the loader gives", nil, ":odd", "Parcel#stow(item)"]].freeze
