# A method of the app gives a job class another `new` while it runs, so
# the booted app shows Ruby's own. The value is what a run of Active Job
# 8.1 showed.
# [name, nil, run-time value, target]
OTHER_JOB = %w[
  OtherJob
  ActiveJob::Base
  ActiveJob::ExecutionState
  ActiveJob::Logging
  ActiveJob::Instrumentation
  ActiveJob::Exceptions
  ActiveJob::Callbacks
  ActiveSupport::Callbacks
  ActiveJob::Execution
  ActiveSupport::Rescuable
  ActiveJob::Enqueuing
  ActiveJob::QueuePriority
  ActiveJob::QueueName
  ActiveJob::QueueAdapter
  ActiveJob::Core
  Object
  ActiveSupport::Tryable
  Kernel
  BasicObject
].freeze
SHOP = {
  "write" => {
    "app/jobs/other_job.rb" => "class OtherJob < ActiveJob::Base\n  def perform(*) = nil\nend\n",
    "app/jobs/j1_job.rb" => "class J1Job < ActiveJob::Base\n  def perform(*) = nil\nend\n",
    "app/models/job_probe.rb" => "class JobProbe\n  def self.p1\n    J1Job.define_singleton_method(:new) { |*| OtherJob.new }\n    J1Job.perform_later(1)\n  end\nend\n"
  }
}.freeze
CASES = [
  ["later new", nil, "Instance[#{OTHER_JOB.inspect}]", "JobProbe.p1"]
].freeze
