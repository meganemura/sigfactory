# A module in front of what reads the arguments back from the queue changes them for every job.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/pack_job.rb" => "class PackJob < ActiveJob::Base\n  def perform(size) = nil\nend\n",
    "config/initializers/odd.rb" => "module OddRead\n  def deserialize(all) = super.map(&:to_s)\nend\nActiveSupport.on_load(:active_job) { ActiveJob::Arguments.singleton_class.prepend(OddRead) }\n",
    "app/models/parcel_sender.rb" => "class ParcelSender\n  def send_all\n    PackJob.perform_later(1)\n  end\nend\n"
  }
}.freeze
CASES = [["JW a module in front of the reader of arguments", nil, '"wide"', "PackJob#perform(size)"]].freeze
