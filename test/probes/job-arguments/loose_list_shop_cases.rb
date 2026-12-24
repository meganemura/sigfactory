# frozen_string_literal: true

# A list and a hash of values that no type says come back from the queue as a
# list and a hash. A hash with indifferent access comes back as one, and a
# relation raises before the job is made, so its job takes the other call.
SHOP = {
  "write" => {
    "app/jobs/list_job.rb" => "class ListJob < ActiveJob::Base\n  def perform(list)\n    list.size\n  end\nend\n",
    "app/jobs/table_job.rb" => "class TableJob < ActiveJob::Base\n  def perform(table)\n    table.size\n  end\nend\n",
    "app/jobs/either_job.rb" => "class EitherJob < ActiveJob::Base\n  def perform(either)\n    either.size\n  end\nend\n",
    "app/models/list_sender.rb" => "class ListSender\n  def self.send_all(any)\n    ListJob.perform_later([any].map { |one| one })\n    TableJob.perform_later({ 1 => any }.merge({ 2 => 3 }))\n    EitherJob.perform_later([any].map { |one| one })\n    EitherJob.perform_later({ 1 => any }.merge({ 2 => 3 }))\n  end\nend\n"
  }
}.freeze
CASES = [
  ["a list", nil, "[:odd, nil, [1]]", "ListJob#perform(list)"],
  ["a hash", nil, "{ 1 => :odd, \"a\" => nil }", "TableJob#perform(table)"],
  ["a list or a hash, a list", nil, "[:odd]", "EitherJob#perform(either)"],
  ["a list or a hash, a hash", nil, "{ 1 => :odd }", "EitherJob#perform(either)"]
].freeze
