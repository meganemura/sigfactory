# frozen_string_literal: true

# Run as a standalone process. Only a new in-memory fixture is used.
require "active_record"
require "sqlite3"
require_relative "reader_contracts"

module VerifiedChanges
  module ScalarReplay
    module_function

    def observed(value)
      case value
      when nil then ".null"
      when true then ".flag true"
      when false then ".flag false"
      else
        tag = { Time => "time", ActiveSupport::TimeWithZone => "zoned" }.fetch(value.class)
        raise "expected whole seconds" unless value.subsec.zero?
        ".#{tag} (#{value.to_i})"
      end
    end

    def run
      ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
      ActiveRecord::Base.connection.create_table(:events) do |t|
        t.datetime :starts_at
        t.boolean :visible
      end
      Time.zone = "UTC"
      code = +"import ReaderObservation\nopen ScalarReader\n"
      counts = Hash.new(0)
      [false, true].each do |aware|
        model = Class.new(ActiveRecord::Base)
        model.table_name = "events"
        model.time_zone_aware_attributes = aware
        [false, true, nil].each do |flag|
          instant = flag.nil? ? nil : Time.utc(2026, 1, 1)
          row = model.create!(starts_at: instant, visible: flag).reload
          { datetime: [instant&.to_i, row.starts_at],
            boolean: [{ false => 0, true => 1, nil => nil }.fetch(flag), row.visible] }.each do |kind, (n, actual)|
            cell = n.nil? ? ".null" : "(.integer #{n})"
            code << "example : decode .#{kind} #{aware} #{cell} = some (#{observed(actual)}) := by decide\n"
            { present: actual.present?, blank: actual.blank?, negate: !actual }.each do |query, answer|
              code << "example : ReaderObservation.observe .#{query} (decode .#{kind} #{aware} #{cell}) = some #{answer} := by decide\n"
            end
            counts[actual.class.name] += 1
          end
        end
      end
      # SQLite accepts non-null text in a datetime column. Normalization
      # is an independent premise, even for a NOT NULL declaration.
      db = ActiveRecord::Base.connection
      db.create_table(:samples) { |t| t.datetime :instant, null: false }
      db.execute("INSERT INTO samples(instant) VALUES ('not-a-time')")
      sample = Class.new(ActiveRecord::Base)
      sample.table_name = "samples"
      invalid = sample.first!
      raise "adapter behavior changed" unless invalid.instant_before_type_cast == "not-a-time" && invalid.instant.nil?
      code << <<~LEAN
        example : ¬ valid .datetime false (.varchar "not-a-time") := by simp [valid]
        example : decode .datetime false (.varchar "not-a-time") = none := rfl
      LEAN
      raise "integer contract changed" unless [0, -1, 42].all? { |i| i.present? && !i.blank? }
      raise "counterexample lost" unless "".blank? && !"x".blank? && false.blank?
      Constructor.verify(code, models: ReaderContracts::MODELS + ["ReaderObservation"])
      { rails: ActiveRecord::VERSION::STRING, sqlite: SQLite3::SQLITE_VERSION, counts: counts, invalid_timestamp: "excluded" }
    end
  end
end

puts JSON.pretty_generate(VerifiedChanges::ScalarReplay.run) if $PROGRAM_NAME == __FILE__
