# A method object of a job's own perform takes any argument.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/pack_job.rb" => "class PackJob < ActiveJob::Base\n  def perform(size) = nil\nend\n",
    "app/models/parcel_sender.rb" => "class ParcelSender\n  def send_all\n    PackJob.perform_later(1)\n    PackJob.new.method(:perform).call(\"wide\")\n  end\nend\n"
  }
}.freeze
CASES = [["JW a method object of perform", nil, '"wide"', "PackJob#perform(size)"]].freeze
