# A generic method can keep an argument other than the one in writer probes.
SHOP = {
  "write" => {
    "app/models/parcel_choice.rb" => "class ParcelChoice\n  attr_writer :café, :📦\n  def accept(row, value) = value\n  def maybe(value, keep) = keep ? value : nil\n  def wrap(value, keep) = keep ? [value] : []\nend\n"
  }
}.freeze
CASES = [
  ["symbol argument", nil, ":row", "ParcelChoice#accept(value)"],
  ["string argument", nil, "'changed'", "ParcelChoice#accept(value)"],
  ["unicode writer", nil, "1", "ParcelChoice#café="],
  ["symbol writer", nil, "1", "ParcelChoice#📦="],
  ["empty wrapped result", nil, "[]", "ParcelChoice#wrap"],
  ["optional result", nil, ":row", "ParcelChoice#maybe"],
  ["wrapped result", nil, "[:row]", "ParcelChoice#wrap"],
  ["generic result", nil, ":row", "ParcelChoice#accept"]
].freeze
