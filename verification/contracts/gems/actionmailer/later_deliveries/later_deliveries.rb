# frozen_string_literal: true

# The contract of what a message delivery's deliver_later gives: the job
# that will deliver the message, or false where a callback or the adapter
# kept it off its queue. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; later_deliveries_conformance.rb hands
# deliveries to their queue.

require_relative "../../../contract"

module Contracts
  class LaterDeliveries < Contract
    about "deliver_later and deliver_later! give the job that delivers the message, or false where a callback or the adapter kept it off its queue."

    stands_on "actionmailer",
      "lib/action_mailer/message_delivery.rb" => [
        "ActionMailer::MessageDelivery#deliver_later: enqueue_delivery :deliver_now, options",
        "ActionMailer::MessageDelivery#deliver_later!: enqueue_delivery :deliver_now!, options",
        "ActionMailer::MessageDelivery#enqueue_delivery: @mailer_class.delivery_job.set(options).perform_later("
      ],
      "lib/action_mailer/parameterized.rb" => [
        "ActionMailer::Parameterized::MessageDelivery#enqueue_delivery: super",
        "ActionMailer::Parameterized::MessageDelivery#enqueue_delivery: @mailer_class.delivery_job.set(options).perform_later("
      ]
    stands_on "activejob",
      "lib/active_job/core.rb" => ["ActiveJob::Core::ClassMethods#set: ConfiguredJob.new(self, options)"],
      "lib/active_job/configured_job.rb" => [
        "ActiveJob::ConfiguredJob#initialize: @job_class = job_class",
        [["ActiveJob::ConfiguredJob#perform_later: job = @job_class.new(...)",
          "ActiveJob::ConfiguredJob#perform_later: enqueue_result = job.enqueue(@options)",
          "ActiveJob::ConfiguredJob#perform_later: enqueue_result"],
         ["ActiveJob::ConfiguredJob#perform_later: @job_class.new(...).enqueue @options"]]
      ],
      "lib/active_job/enqueuing.rb" => [
        "ActiveJob::Enqueuing#enqueue: if successfully_enqueued?",
        "ActiveJob::Enqueuing#enqueue: self",
        "ActiveJob::Enqueuing#enqueue: false"
      ]
    at_run_time "the delivery_job of a mailer", guarded: "the booted app says that each mailer has a class of Active Job there, and no file of the app but its configuration names delivery_job " \
      "(the mail_delivery_jobs gate)"
    at_run_time "@mailer_class of a delivery", free: "the type names the class of every job, whichever mailer the delivery is of"
    at_run_time "the enqueue callbacks and the queue adapter of the job's class", free: "what they give is dropped: enqueue ends with the job itself or false"
    observed_by "later_deliveries_conformance"

    CONFIGURED = "ActiveJob::ConfiguredJob"
    ENQUEUES = %w[ActionMailer::MessageDelivery#enqueue_delivery ActionMailer::Parameterized::MessageDelivery#enqueue_delivery].freeze
    JOBS = %W[ActiveJob::Core::ClassMethods#set #{CONFIGURED}#perform_later ActiveJob::Enqueuing#enqueue].freeze
    TYPE = "(?untyped options) -> (::ActiveJob::Base | false)"

    # A job class that answers set, enqueue, or new with a def of its own
    # can give any value, and so can a delivery with another
    # enqueue_delivery, so each type is closed over them.
    %w[deliver_later deliver_later!].each do |name|
      method = "ActionMailer::MessageDelivery##{name}"
      gives method, TYPE, by: [method, *ENQUEUES, *JOBS, "#{CONFIGURED}#initialize"], calls: [*ENQUEUES, *JOBS], closed: true, makes: ["ActiveJob::Base", CONFIGURED], expands: "mail_delivery_jobs"
    end

    # What each call gave, by how the job fared: the job itself, or false.
    ENDINGS = { "taken" => "job", "refused" => "false", "halted" => "false", "own_job" => "job", "parameterized" => "job", "parameterized_refused" => "false",
                "strict" => "job", "strict_refused" => "false" }.freeze
    # The ending of the model that each row of the conformance runs.
    MODEL = { "taken" => "taken", "refused" => "refused", "halted" => "halted", "own_job" => "taken", "parameterized" => "taken", "parameterized_refused" => "refused",
              "strict" => "taken", "strict_refused" => "refused" }.freeze
    VALUES = { "job" => ".job", "false" => ".falseValue" }.freeze

    def self.write(page)
      page.observed(endings: ENDINGS)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("endings")
      rows = MODEL.map { |name, ending| lean.tuple(lean.tag(ending), VALUES.fetch(seen.fetch(name), ".other")) }
      lean.decide "agrees", lean.list(rows), about: "Each delivery gave the job its queue took, and false for a job that was refused or halted."
    end

    def self.examples(_probe, _report) = nil
  end
end
