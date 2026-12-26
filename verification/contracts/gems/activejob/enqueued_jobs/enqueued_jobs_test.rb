# frozen_string_literal: true

# What the contract gives the gem: the calls that hand a job to its queue
# give the job or false, each closed over the methods a job class may
# answer; it puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "enqueued_jobs"

class EnqueuedJobsTest < Minitest::Test
  include Contracts::ContractCase

  GIVES = Contracts::EnqueuedJobs.gives.to_h { [_1.fetch(:method), _1] }.freeze

  def test_the_gem_gets_the_job_or_false
    assert_equal({
      "ActiveJob::Enqueuing#enqueue" => "(?untyped options) -> (self | false)",
      "ActiveJob::Enqueuing::ClassMethods#perform_later" => "(*untyped, **untyped) ?{ (instance) -> untyped } -> (instance | false)",
      "ActiveJob::Core::ClassMethods#set" => "(?untyped options) -> ::ActiveJob::ConfiguredJob",
      "ActiveJob::ConfiguredJob#perform_later" => "(*untyped, **untyped) ?{ (::ActiveJob::Base) -> untyped } -> (::ActiveJob::Base | false)"
    }, GIVES.transform_values { _1.fetch(:type) })
  end

  # A job class with an enqueue of its own can give any value.
  def test_each_call_is_closed_over_the_enqueue_of_the_job
    assert(GIVES.each_value.all? { _1.fetch(:closed) })
    GIVES.each { |name, given| assert_includes given.fetch(:calls), "ActiveJob::Enqueuing#enqueue" if name.end_with?("#perform_later") }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("enqueued_jobs", text: "class ::Parcel\nend\n", sources: {}, seen: { endings: Contracts::EnqueuedJobs::ENDINGS })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
