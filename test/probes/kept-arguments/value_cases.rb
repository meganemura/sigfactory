# A generic method can keep an argument other than the one in writer probes.
SHOP = {
  "write" => {
    "app/models/parcel_choice.rb" => "class ParcelChoice\n  def accept(row, value) = value\nend\n"
  }
}.freeze
CASES = [
  ["symbol argument", nil, ":row", "ParcelChoice#accept(value)"],
  ["string argument", nil, "'changed'", "ParcelChoice#accept(value)"],
  ["generic result", nil, ":row", "ParcelChoice#accept"]
].freeze
