# frozen_string_literal: true

# Checks ahead of `super` in the writers of Current.
SHOW = %w[badge_use].freeze
NAMES = %w[plain sure_of other_raise asked_twice quiet_raise].freeze
BODIES = {
  "plain" => "    super\n",
  "sure_of" => "    raise TypeError unless Customer === value\n    super\n",
  "asked_twice" => "    raise TypeError unless Customer === value\n    raise ArgumentError, \"no\" if value.nil?\n    super\n",
  "quiet_raise" => "    raise TypeError unless Order === value\n    super\n  end\n  def self.late = Current.quiet_raise = Order.first!\n  def self.set_it = set(quiet_raise: Order.first!) { Current.quiet_raise }\n  def spare\n",
  "other_raise" => "    raise TypeError unless Order === value\n    super\n"
}.freeze
WRITE = {
  "app/models/badge_use.rb" => "class BadgeUse\n" + NAMES.map { |n| "  def give_#{n}\n    Current.#{n} = Customer.first!\n    1\n  rescue TypeError\n    2\n  end\n\n  def read_#{n} = Current.#{n}&.id&.to_s\n" }.join("\n") + "end\n",
  "app/models/current.rb" => "class Current < ActiveSupport::CurrentAttributes\n  attribute :customer\n  delegate :name, to: :customer, prefix: true, allow_nil: true\n" + NAMES.map { |n| "  attribute :#{n}\n  def #{n}=(value)\n#{BODIES[n]}  end\n" }.join + "end\n"
}
RUNNER = <<'R'
Customer.first || Customer.new(email: "a@b", name: "x").save(validate: false)
u = BadgeUse.new
Order.first || Order.new(customer_id: Customer.first.id).save(validate: false)
%w[plain sure_of other_raise asked_twice quiet_raise].each { |n| u.public_send("give_#{n}"); puts "#{n} reads #{u.public_send("read_#{n}").class}" }
R
