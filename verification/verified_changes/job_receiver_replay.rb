# frozen_string_literal: true

require "active_record"
require "active_job"
require "globalid"
require "json"

GlobalID.app = "reader-check"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:notes) { |t| t.text :body }

class Note < ActiveRecord::Base
  include GlobalID::Identification
end

note = Note.create!(body: "old")
wire = JSON.generate(ActiveJob::Arguments.serialize([note]))
note.update!(body: "new")
fresh = ActiveJob::Arguments.deserialize(JSON.parse(wire)).fetch(0)
raise unless fresh.instance_of?(Note) && fresh.id == note.id && fresh.body == "new"
note.destroy!
begin
  ActiveJob::Arguments.deserialize(JSON.parse(wire))
  raise "expected deleted record to fail"
rescue ActiveJob::DeserializationError
  # No successful delivery.
end
begin
  ActiveJob::Arguments.serialize([Note.new])
  raise "expected missing id to fail"
rescue ActiveJob::SerializationError
  # No supported wire reference.
end
puts "Reload retained model and id, observed updated content and rejected missing records and unsaved inputs."

values = [nil, "", "new"]
values.product(values).each do |sent, delivered|
  record = Note.create!(body: sent)
  payload = JSON.generate(ActiveJob::Arguments.serialize([record]))
  record.update!(body: delivered)
  loaded = ActiveJob::Arguments.deserialize(JSON.parse(payload)).fetch(0)
  raise "execution snapshot mismatch" unless loaded.body == delivered
  raise "removal witness mismatch" unless (loaded.body.to_s != loaded.body) == delivered.nil?
  raise "fallback mismatch" unless loaded.body.to_s == (loaded.body || "")
end
puts "Nine enqueue and delivery combinations agree with execution-time comparison."
