# frozen_string_literal: true

# A job hands what it was given to its own private methods, so their
# parameters take the type of the calls of perform_later.
SHOP = {
  "write" => {
    "app/jobs/reminder_job.rb" => <<~RUBY,
      class ReminderJob < ActiveJob::Base
        def perform(order)
          deliver_to(order) if due?(order)
        end

        private

        def due?(order) = order.persisted?
        def deliver_to(order) = order.summary
      end
    RUBY
    "app/models/reminders.rb" => <<~RUBY
      class Reminders
        def self.send_all = ReminderJob.perform_later(Order.first!)
      end
    RUBY
  }
}.freeze
ORDER = "Instance[%w[Order ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
CASES = [
  ["handed to perform", nil, ORDER, "ReminderJob#perform(order)"],
  ["handed to a question", nil, ORDER, "ReminderJob#due?(order)"],
  ["handed to a method", nil, ORDER, "ReminderJob#deliver_to(order)"],
  ["the question", nil, "true", "ReminderJob#due?"]
].freeze
