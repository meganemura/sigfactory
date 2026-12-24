# frozen_string_literal: true

# A library builds the name of a private method from a part that the app
# writes, and calls it with a value of its own. The type that sigfactory gives
# the parameter comes from the calls in the app alone. Each value is what Ruby
# gave in the booted shop (Rails 8.1.4.1). Run with bin/probe.
KEEP = "\n  attr_reader :kept\n\n  private\n\n"
SHOP = { "write" => {
  "app/models/crate.rb" => "class Crate\n  def go = held(1)\n#{KEEP}  def held(item) = @kept = item\nend\n",
  # The use that Rails documents for ActiveModel::AttributeMethods.
  "app/models/prefixed_crate.rb" => "class PrefixedCrate\n  include ActiveModel::AttributeMethods\n  attribute_method_prefix \"held_\"\n  define_attribute_methods :shade\n  def shade = 1\n  def go = held_attribute(1)\n#{KEEP}  def held_attribute(item) = @kept = item\nend\n",
  "app/models/suffixed_crate.rb" => "class SuffixedCrate\n  include ActiveModel::AttributeMethods\n  attribute_method_suffix \"_label\"\n  define_attribute_methods :shade\n  def shade = 1\n  def go = attribute_label(1)\n#{KEEP}  def attribute_label(item) = @kept = item\nend\n",
  # has_secure_token sends "carrier=" with a token.
  "app/models/token_crate.rb" => "class TokenCrate < ApplicationRecord\n  self.table_name = \"tracking_shipments\"\n  has_secure_token :carrier, on: :initialize\n  def go = self.carrier = 1\n#{KEEP}  def carrier=(item)\n    @kept = item\n  end\nend\n",
  # The fields of a date select: DatedCrate.new("expires_on(1i)" => "2026", ...).
  "app/models/dated_crate.rb" => "class DatedCrate < ApplicationRecord\n  self.table_name = \"coupons\"\n  def go = self.expires_on = 1\n#{KEEP}  def expires_on=(item)\n    @kept = item\n  end\nend\n",
  # set_callback of an object, where the scope has the kind and the name.
  "app/models/callback_crate.rb" => "class CallbackCrate\n  def go = after_paint(1)\n#{KEEP}  def after_paint(item) = @kept = item\nend\n",
  "app/models/painted_crate.rb" => "class PaintedCrate\n  include ActiveSupport::Callbacks\n  define_callbacks :paint, scope: [:kind, :name]\n  set_callback :paint, :after, CallbackCrate.new\n  def paint = run_callbacks(:paint) { 1 }\nend\n"
} }.freeze
CASES = [
  ["control", nil, "1", "Crate#held(item)"],
  ["a prefix of attribute methods", nil, "\"shade\"", "PrefixedCrate#held_attribute(item)"],
  ["a suffix of attribute methods", nil, "\"shade\"", "SuffixedCrate#attribute_label(item)"],
  ["a setter that has_secure_token calls", nil, "\"token\"", "TokenCrate#carrier=(item)"],
  ["a setter that a date in parts comes to", nil, "{ 1 => 2026, 2 => 1 }", "DatedCrate#expires_on=(item)"],
  ["the object of a callback", nil, "Object.new", "CallbackCrate#after_paint(item)"]
].freeze
