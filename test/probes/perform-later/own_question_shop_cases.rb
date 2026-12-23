# perform_later asks its first argument whether it is a job of the class, and
# an object of the app that says yes is enqueued in the job's place. The
# value is what a run of Active Job 8.1 showed.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/j1_job.rb" => "class J1Job < ActiveJob::Base\n  def perform(*) = nil\nend\n",
    "app/models/pretend.rb" => "class Pretend\n  def is_a?(_) = true\n  def enqueue(*) = :odd\nend\n",
    "app/models/job_probe.rb" => "class JobProbe\n  def self.p1 = J1Job.perform_later(Pretend.new)\n  def self.p2 = J1Job.set(wait: 1).perform_later(Pretend.new)\nend\n"
  }
}.freeze
CASES = [
  ["an argument that says it is a job", nil, ":odd", "JobProbe.p1"]
].freeze
