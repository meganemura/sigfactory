# frozen_string_literal: true

# Ruby hands the hook of a class above each class below it.
SHOP = {
  "write" => {
    "app/models/parcel.rb" => "class Parcel < Upper\n  def stow(item) = @kept = item\nend\n",
    "app/models/finder.rb" => "class Finder\n  ORDER = [:stow, :odd].freeze\n  def plain = Parcel.new.stow(1)\n  def go = plain && Upper.seen.last.new.public_send(*ORDER)\nend\n",
    "app/models/upper.rb" => "class Upper\n  def self.seen = @@seen\n  def self.inherited(below)\n    super\n    (@@seen ||= []) << below\n  end\nend\n"
  }
}.freeze
CASES = [["a hook that keeps the class", nil, ":odd", "Parcel#stow(item)"]].freeze
