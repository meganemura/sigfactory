# A record comes back from the queue by the name of its class, so a model that gives another name comes back as a record of another model. The control beside
# it is a model with its own name.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/pack_job.rb" => "class PackJob < ActiveJob::Base\n  def perform(parcel) = nil\nend\n",
    "app/jobs/crate_job.rb" => "class CrateJob < ActiveJob::Base\n  def perform(crate) = nil\nend\n",
    "app/models/parcel.rb" => "class Parcel < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.to_s = \"Crate\"\nend\n",
    "app/models/crate.rb" => "class Crate < ApplicationRecord\n  self.table_name = \"customers\"\nend\n",
    "app/models/parcel_sender.rb" => "class ParcelSender\n  def send_all\n    PackJob.perform_later(Parcel.last!)\n    CrateJob.perform_later(Crate.last!)\n  end\nend\n"
  }
}.freeze
CRATE = "Instance[%w[Crate ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
CASES = [
  ["a model with a name of its own", nil, CRATE, "PackJob#perform(parcel)"],
  ["a model with a name of its own, control", nil, CRATE, "CrateJob#perform(crate)"]
].freeze
