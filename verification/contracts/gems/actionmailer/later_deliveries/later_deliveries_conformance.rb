# frozen_string_literal: true

# Hands deliveries of mailers of its own to their queue in the booted
# application: one the adapter takes, one it refuses with an EnqueueError,
# one whose job halts in a callback, one of a mailer with a job class of
# its own, and one with params, by deliver_later and deliver_later!. It
# hands the contract what each call gave.

require_relative "../../../conformance"

module LaterDeliveriesConformance
end

Contracts::Conformance.run("later_deliveries", plan: :required) do |check|
  require "action_mailer"
  require "active_job"
  # The answer is what the process prints, and Active Job of Rails 8.2 logs
  # there too.
  ActiveJob::Base.logger = Logger.new(nil)

  # What an adapter gives is dropped, so these give a value that is
  # neither a job nor false.
  taking = Class.new(ActiveJob::QueueAdapters::AbstractAdapter) do
    def self.name = "TakingAdapter"
    def enqueue(_job) = :taken
    def enqueue_at(_job, _timestamp) = :taken
  end.new
  refusing = Class.new(ActiveJob::QueueAdapters::AbstractAdapter) do
    def self.name = "RefusingAdapter"
    def enqueue(_job) = raise(ActiveJob::EnqueueError, "refused")
    def enqueue_at(_job, _timestamp) = raise(ActiveJob::EnqueueError, "refused")
  end.new

  job = lambda do |adapter, &body|
    Class.new(ActionMailer::MailDeliveryJob) do
      self.queue_adapter = adapter
      class_eval(&body) if body
    end
  end
  names = LaterDeliveriesConformance
  names.const_set(:TakenJob, job.(taking))
  names.const_set(:RefusedJob, job.(refusing))
  names.const_set(:HaltedJob, job.(taking) { before_enqueue { throw :abort } })
  own = Class.new(ActiveJob::Base) do
    self.queue_adapter = taking
    def perform(*) = nil
  end
  names.const_set(:OwnJob, own)

  mailer = lambda do |name, delivery_job|
    names.const_set(name, Class.new(ActionMailer::Base) do
      self.delivery_method = :test
      self.delivery_job = delivery_job
      default from: "parcels@example.com"
      define_method(:notice) { |*| mail(to: "customer@example.com", subject: "Parcel") { |format| format.text { render plain: "Where is it?" } } }
    end)
  end
  taken = mailer.(:TakenMailer, names::TakenJob)
  refused = mailer.(:RefusedMailer, names::RefusedJob)
  halted = mailer.(:HaltedMailer, names::HaltedJob)
  own_job = mailer.(:OwnJobMailer, names::OwnJob)

  root = Gem.loaded_specs.fetch("actionmailer").full_gem_path
  %i[deliver_later deliver_later!].each do |name|
    check.holds("a delivery answers #{name} with the def of the locked file") do
      ActionMailer::MessageDelivery.instance_method(name).source_location&.first == File.join(root, "lib/action_mailer/message_delivery.rb")
    end
  end

  saw = lambda { |value| value.is_a?(ActiveJob::Base) ? "job" : value == false ? "false" : value.class.name }
  endings = check.observing do
    check.holds("a delivery whose message was read refuses to be sent later") do
      delivery = taken.notice
      delivery.message
      begin
        delivery.deliver_later
        false
      rescue RuntimeError
        true
      end
    end
    { "taken" => saw.(taken.notice.deliver_later), "refused" => saw.(refused.notice.deliver_later(queue: "slow")), "halted" => saw.(halted.notice.deliver_later),
      "own_job" => saw.(own_job.notice("a").deliver_later(wait: 60)), "parameterized" => saw.(taken.with(order: 1).notice.deliver_later),
      "parameterized_refused" => saw.(refused.with(order: 1).notice.deliver_later), "strict" => saw.(taken.notice.deliver_later!),
      "strict_refused" => saw.(refused.with(order: 1).notice.deliver_later!) }
  end
  check.saw(endings:)
end
