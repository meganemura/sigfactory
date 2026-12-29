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
    about "perform_now gives what perform gives, false where a before_perform callback halts the job, and the error that a handler took, the one that was raised or a cause of it, where the handler did not raise again; queue_as takes a name, or a block that runs with the job as self."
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
    at_run_time "queue_name_prefix", assumed: "it is set before queue_as runs, and stays; the model takes it as it stands then, or none"
    at_run_time "default_queue_name", assumed: "it is set before queue_as runs, and stays; the model takes the name that stands for no name"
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
      endings = SEEN.dig(:results, "perform_now").keys.map { |ending| lean.tuple("(#{ENDINGS.fetch(ending, ".error true")})", "(#{gave.fetch(results.fetch("perform_now").fetch(ending))})") }
      lean.decide "performs", lean.list(endings), about: "perform_now gave the value of perform, false, the handled error, or raised."
      queues = NAMES.flat_map do |given, asked|
        plain, prefixed = results.fetch("queue").fetch(given)
        [[false, plain], [true, prefixed]].map { |prefix, name| lean.tuple(prefix, asked, lean.tuple(name.start_with?("app_"), lean.tag(name.delete_prefix("app_")))) }
      end
      lean.decide "queues", lean.list(queues), about: "The queue was the name that was given, or the default one, behind the prefix."
      lean.decide "blockRunsOn", lean.tag(results.fetch("self") == "job" ? "job" : "other"), about: "The block of queue_as ran with the job as self."
    end

    def self.examples(_probe, _report) = nil
  end
end
