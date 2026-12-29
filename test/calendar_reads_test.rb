# frozen_string_literal: true

require "test_helper"

class CalendarReadsTest < Minitest::Test
  MODEL = <<~RUBY
    class ClockReading < ApplicationRecord
      self.table_name = "tracking_scans"
      self.primary_key = "scanned_at"

      def self.changed
        row = ClockReading.new
        row.attributes = { scanned_at: Time.now, id: 49 }
        row.scanned_at&.iso8601 # wrong
      end

      def self.normal
        row = ClockReading.new
        row.attributes = { id: 49, scanned_at: Time.now }
        row.scanned_at&.iso8601
      end

      def self.intervening
        row = ClockReading.new
        row.attributes = { scanned_at: Time.now }
        row[:id] = 49
        row.scanned_at&.iso8601 # wrong
      end

      def self.bad_method
        row = ClockReading.new
        row.attributes = { scanned_at: Time.now }
        row.scanned_at&.iso86012 # wrong
      end

      def self.second
        row = ClockReading.new
        row.attributes = { scanned_at: Time.now }
        row.scanned_at&.iso8601
      end
    end
  RUBY

  def test_check_reads_the_last_assignment_and_keeps_real_refusals
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      path = "app/models/clock_reading.rb"
      Probe.write(dir, path, MODEL)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", path)
      wrong = MODEL.lines.each_index.select { MODEL.lines[_1].include?("# wrong") }.map(&:succ)
      assert_equal wrong, out.scan(/clock_reading\.rb:(\d+):\d+: \[error\]/).flatten.map(&:to_i).uniq.sort, out + err
      assert_equal MODEL, File.read(File.join(dir, path))
    end
  end
end
