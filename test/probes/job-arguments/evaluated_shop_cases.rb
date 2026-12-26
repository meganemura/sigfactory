# A block that runs on the class of a job calls perform_later with no
# receiver. Nothing says which class that is, so it counts for every job, and
# no job of the file keeps a type.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/pack_job.rb" => "class PackJob < ActiveJob::Base\n  def perform(size) = nil\nend\n",
    "app/models/pack_sender.rb" => <<~RUBY
      class PackSender
        def send_all = PackJob.perform_later(1)

        def send_wide = PackJob.class_eval { perform_later("wide") }
      end
    RUBY
  }
}.freeze
CASES = [["JW a block that runs on the class of the job", nil, '"wide"', "PackJob#perform(size)"]].freeze
