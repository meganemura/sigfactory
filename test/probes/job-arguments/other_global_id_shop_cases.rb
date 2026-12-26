# A model that gives the Global ID of another record comes back from the queue as that record.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/pack_job.rb" => "class PackJob < ActiveJob::Base\n  def perform(size) = nil\nend\n",
    "app/models/tag2.rb" => "class Tag2 < ApplicationRecord\n  self.table_name = \"customers\"\n  def to_global_id(*) = Coupon.create!(code: \"z\", percent: 1).to_global_id\nend\n",
    "app/models/parcel_sender.rb" => "class ParcelSender\n  def send_all\n    PackJob.perform_later(Tag2.create!(name: \"a\", email: \"a@example.com\"))\n  end\nend\n"
  }
}.freeze
CASES = [["JW a model with a Global ID of its own", nil, ":odd", "PackJob#perform(size)"]].freeze
