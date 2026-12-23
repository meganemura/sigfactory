# The control: no job class replaces anything, and a text that only spells
# perform_later takes no type away. The value is what a run of Active Job
# 8.1 showed.
# [name, nil, run-time value, target]
J6_JOB = %w[
  J6Job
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
    "app/jobs/j6_job.rb" => "class J6Job < ActiveJob::Base\n  def perform(*) = nil\nend\n",
    "app/models/job_probe.rb" => "class JobProbe\n  def self.p1 = J6Job.perform_later(1)\n  def self.p2 = [:perform_later, \"perform_later\"].size\nend\n"
  }
}.freeze
CASES = [
  ["plain job", nil, "Instance[#{J6_JOB.inspect}]", "JobProbe.p1"]
].freeze
