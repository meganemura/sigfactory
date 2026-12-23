# A job class whose own `new` gives another job, alone in the app, so no
# other replacement hides it. The value is what a run of Active Job 8.1
# showed. J6 is the control.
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
    "app/jobs/other_job.rb" => "class OtherJob < ActiveJob::Base\n  def perform(*) = nil\nend\n",
    "app/jobs/j4_job.rb" => "class J4Job < ActiveJob::Base\n  class << self\n    def new(*) = OtherJob.new\n  end\n  def perform(*) = nil\nend\n",
    "app/jobs/j6_job.rb" => "class J6Job < ActiveJob::Base\n  def perform(*) = nil\nend\n",
    "app/models/job_probe.rb" => "class JobProbe\n  def self.p1 = J4Job.perform_later(1)\n  def self.p2 = J6Job.perform_later(1)\nend\n"
  }
}.freeze
CASES = [
  ["singleton new", nil, "Instance[#{OTHER_JOB.inspect}]", "JobProbe.p1"],
  ["singleton new, control", nil, "Instance[#{J6_JOB.inspect}]", "JobProbe.p2"]
].freeze
