# frozen_string_literal: true

# `after_commit :told` names a method that Active Record runs with nothing.
# In the block of an event, AASM has an after_commit of its own, which hands
# the method what the event got. BASE is the checkout whose shop is copied, and
# aasm 6.0.0 must be in the folder of its gems. ONLY names the one form.

FIXTURE = "#{ENV.fetch("BASE")}/test/fixture/shop"
SUM = "c96ce60ea9574eb194e33f29d801be430b8cade2f31c8a5d137a9870ee39d404"
lock = File.read("#{FIXTURE}/Gemfile.lock")
lock = lock.sub(/^    (?=action_text-trix|actioncable)/, "    aasm (6.0.0)\n      concurrent-ruby (~> 1.0)\n    ")
lock = lock.sub(/^CHECKSUMS\n/) { |head| "#{head}  aasm (6.0.0) sha256=#{SUM}\n" }.sub(/^DEPENDENCIES\n/) { |head| "#{head}  aasm (= 6.0.0)\n" }
EVENT = "include AASM\n  aasm column: :body do\n    state :fresh, initial: true\n    state :sent\n    event :ship do\n      %s\n      transitions from: :fresh, to: :sent\n    end\n  end\n"
FORMS = {
  "control" => "after_commit :told",
  "in an event" => format(EVENT, "after_commit :told"),
  "a list in an event" => format(EVENT, "after_commit %i[told]"),
  "an option of an event" => format(EVENT, "").sub("event :ship do", "event :ship, after_commit: :told do")
}.freeze
ONLY = ENV.fetch("ONLY")
SHOP = { "write" => {
  "Gemfile" => "#{File.read("#{FIXTURE}/Gemfile")}\ngem \"aasm\", \"6.0.0\"\n",
  "Gemfile.lock" => lock,
  "app/models/shipment.rb" => "class Shipment < ApplicationRecord\n  self.table_name = \"comments\"\n  #{FORMS.fetch(ONLY)}\n  def go = told(1)\n  attr_reader :kept\n\n  private\n\n  def told(item) = @kept = item\nend\n",
  "app/models/desk.rb" => "class Desk\n  def ship(parcel) = parcel.ship!(\"x\")\nend\n"
} }.freeze
CASES = [["aasm: #{ONLY}", nil, ONLY == "control" ? "1" : "\"x\"", "Shipment#told(item)"]].freeze
