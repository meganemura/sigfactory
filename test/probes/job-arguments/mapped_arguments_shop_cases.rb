# A callback of every job may take the list of arguments by the name of its reader, and change it.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/pack_job.rb" => "class PackJob < ActiveJob::Base\n  def perform(size) = nil\nend\n",
    "config/initializers/odd.rb" => "ActiveSupport.on_load(:active_job) { before_perform { |job| [job].map(&:arguments).each { |list| list[0] = \"wide\" } } }\n",
    "app/models/parcel_sender.rb" => "class ParcelSender\n  def send_all\n    PackJob.perform_later(1)\n  end\nend\n"
  }
}.freeze
CASES = [["JW a callback that maps the jobs to their arguments", nil, '"wide"', "PackJob#perform(size)"]].freeze
