# frozen_string_literal: true

require "active_support/all"
require "active_record"
require "active_job"
require "globalid"
require_relative "../lean/selector_replay"

GlobalID.app = "replay"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:replay_rows) { |t| t.integer :payload }

class ReplayRow < ActiveRecord::Base
  include GlobalID::Identification
end

begin
  ActiveJob::Arguments.serialize([ReplayRow.new])
  raise "unsaved row unexpectedly serialized"
rescue ActiveJob::SerializationError
  # No model key yet.
end

lines = ["import RestReceiver", "open Sigfactory.RestReceiver"]
row = ReplayRow.create!(payload: 1)
wire = JSON.generate(ActiveJob::Arguments.serialize([row]))
[1, 2, nil, 3].each do |expected|
  case expected
  when 2 then row.update!(payload: 2)
  when nil then row.destroy!
  when 3 then ReplayRow.create!(id: row.id, payload: 3)
  end
  begin
    values = ActiveJob::Arguments.deserialize(JSON.parse(wire))
    raise unless expected && values.size == 1 && values.first.payload == expected
    result = "some [#{values.first.payload}]"
  rescue ActiveJob::DeserializationError => e
    raise unless expected.nil? && e.cause.is_a?(ActiveRecord::RecordNotFound)
    result = "none"
  end
  value = expected ? "some #{expected}" : "none"
  lines << "#guard reload (fun k => if k == #{row.id} then #{value} else none) #{row.id} == #{result}"
end
SelectorReplay.verify(lines)
puts "Unsaved refusal and four reload observations passed"
