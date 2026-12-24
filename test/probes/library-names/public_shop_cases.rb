# frozen_string_literal: true

# A library joins the name of a public method and hands it a value of its own.
# Each value is what Ruby gave in the booted shop (Rails 8.1.4.1), but for the
# link and the matchers, whose page and spec are not run.
SHOP = { "write" => {
  "app/models/crate.rb" => "class Crate\n  attr_reader :kept\n  def pack(item) = @kept = item\n  def go = pack(1)\nend\n",
  "app/models/nest.rb" => "class Nest < ApplicationRecord\n  self.table_name = \"line_items\"\n  belongs_to :keeper, class_name: \"Order\", foreign_key: :order_id\n  accepts_nested_attributes_for :keeper\n  attr_reader :kept\n  def build_keeper(item) = @kept = item\n  def go = build_keeper(1)\nend\n",
  "app/models/locker.rb" => "class Locker < ApplicationRecord\n  self.table_name = \"customers\"\n  attr_reader :kept\n  attribute :pin_digest, :string\n  def self.open(pin) = authenticate_by(email: \"a\", pin: pin)\n  def authenticate_pin(item) = @kept = item\n  def go = authenticate_pin(1)\nend\n",
  "app/helpers/crate_links_helper.rb" => "module CrateLinksHelper\n  def crate_path(item) = \"/crates/\#{item}\"\n  def first_crate = crate_path(1)\nend\n",
  "app/models/chest.rb" => "class Chest\n  attr_reader :kept\n  def heavy?(item) = @kept = item\n  def has_lid?(item) = @kept = item\n  def flat?(item) = @kept = item\n  def go = [heavy?(1), has_lid?(1), flat?(1)]\nend\n",
  "spec/models/chest_spec.rb" => "require \"rails_helper\"\nRSpec.describe Chest do\n  it { is_expected.to be_a_heavy(\"x\") }\n  it { is_expected.to have_lid(\"x\") }\nend\n"
} }.freeze
CASES = [
  ["control", nil, "1", "Crate#pack(item)"],
  ["the attributes of a nested record", nil, "{ \"note\" => \"x\" }", "Nest#build_keeper(item)"],
  ["a secret that authenticate_by checks", nil, "\"x\"", "Locker#authenticate_pin(item)"],
  ["the record of a link", nil, "Object.new", "CrateLinksHelper#crate_path(item)"],
  ["a predicate that be_a_ asks", nil, "\"x\"", "Chest#heavy?(item)"],
  ["a predicate that have_ asks", nil, "\"x\"", "Chest#has_lid?(item)"],
  ["a predicate that no matcher asks", nil, "1", "Chest#flat?(item)"]
].freeze
