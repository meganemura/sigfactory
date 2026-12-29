# frozen_string_literal: true

# The contract of perform_now and queue_as: what a job run at once gives,
# and the name of the queue that a job is sent to. README.md beside this
# file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type:
# ../enqueued_jobs types perform_later. It loads no gem;
# performed_jobs_conformance.rb runs the jobs.

require_relative "../../../contract"

module Contracts
  class PerformedJobs < Contract
    about "perform_now gives what perform gives, false where a before_perform callback halts the job, and the error itself where a handler took it and did not raise again; queue_as takes a name, or a block that runs with the job as self."
    after "enqueued_jobs"

    stands_on "activejob",
      "lib/active_job/execution.rb" => [
        "ActiveJob::Execution::ClassMethods#perform_now: job_or_instantiate(...).perform_now",
        "ActiveJob::Execution#perform_now: _perform_job",
        "ActiveJob::Execution#perform_now: return handled if handled",
        "ActiveJob::Execution#_perform_job: perform(*arguments)"
      ],
      "lib/active_job/queue_name.rb" => [
        "ActiveJob::QueueName::ClassMethods#queue_as: self.queue_name = block",
        "ActiveJob::QueueName::ClassMethods#queue_as: self.queue_name = queue_name_from_part(part_name)",
        "ActiveJob::QueueName::ClassMethods#queue_name_from_part: queue_name = part_name || default_queue_name",
        "ActiveJob::QueueName#queue_name: @queue_name = self.class.queue_name_from_part(instance_exec(&@queue_name))"
      ]
    stands_on "activesupport",
      "lib/active_support/rescuable.rb" => ["ActiveSupport::Rescuable::ClassMethods#rescue_with_handler: exception"]
    at_run_time "queue_name_prefix", free: "the model takes the prefix as it stands, or none"
    at_run_time "default_queue_name", free: "the model takes the name that stands for no name"
    at_run_time "the handlers of rescue_from, retry_on, and discard_on", free: "the model takes whether one of them took the error"
    observed_by "performed_jobs_conformance"

    # What perform_now gave by how the job ended; and the queue of a job by
    # what queue_as took, without a prefix and with one.
    SEEN = {
      results: {
        "perform_now" => {
          "gives a value" => "value", "gives nil" => "nil", "halted" => "false", "error with no handler" => "raised",
          "error for rescue_from" => "error", "error for discard_on" => "error", "error for retry_on" => "error"
        },
        "queue" => {
          "nothing" => %w[default app_default], "a symbol" => %w[mail app_mail], "a string" => %w[mail app_mail],
          "a block that gives a name" => %w[mail app_mail], "a block that gives nil" => %w[default app_default]
        },
        "self" => "job"
      }
    }.freeze
    ENDINGS = { "gives a value" => ".gives .value", "gives nil" => ".gives .nothing", "halted" => ".halted", "error with no handler" => ".error false" }.freeze
    NAMES = { "nothing" => "none", "a symbol" => "(some .mail)", "a string" => "(some .mail)", "a block that gives a name" => "(some .mail)", "a block that gives nil" => "none" }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      gave = { "value" => ".value .value", "nil" => ".value .nothing", "false" => ".false", "error" => ".error", "raised" => ".raised" }
      endings = results.fetch("perform_now").map { |ending, seen| lean.tuple("(#{ENDINGS.fetch(ending, ".error true")})", "(#{gave.fetch(seen)})") }
      lean.decide "performs", lean.list(endings), about: "perform_now gave the value of perform, false, the handled error, or raised."
      queues = results.fetch("queue").flat_map do |given, (plain, prefixed)|
        [[false, plain], [true, prefixed]].map { |prefix, name| lean.tuple(prefix, NAMES.fetch(given), lean.tuple(name.start_with?("app_"), lean.tag(name.delete_prefix("app_")))) }
      end
      lean.decide "queues", lean.list(queues), about: "The queue was the name that was given, or the default one, behind the prefix."
      lean.decide "blockRunsOn", lean.tag(results.fetch("self") == "job" ? "job" : "other"), about: "The block of queue_as ran with the job as self."
    end

    def self.examples(_probe, _report) = nil
  end
end
