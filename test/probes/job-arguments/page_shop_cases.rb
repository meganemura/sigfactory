# A partial that no render names has no Ruby that the checker reads, and it
# may run a job all the same.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/jobs/paged_job.rb" => "class PagedJob < ActiveJob::Base\n  def perform(size) = nil\nend\n",
    "app/views/orders/_wide.html.erb" => "<% PagedJob.perform_later(\"wide\") %>\n",
    "app/models/parcel_sender.rb" => "class ParcelSender\n  def send_all\n    PagedJob.perform_later(1)\n  end\nend\n"
  }
}.freeze
CASES = [["JP a call in a page that no render names", nil, '"wide"', "PagedJob#perform(size)"]].freeze
