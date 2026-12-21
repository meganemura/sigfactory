# frozen_string_literal: true

require "active_record"
require "sqlite3"
require_relative "../lean/selector_replay"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:samples) { |t| t.integer :a, :b, :c }
class Sample < ActiveRecord::Base
end
columns = %i[a b c]
id = Sample.create!(a: 7, b: 7, c: 7).id
lines = ["import AttributeRead", "open Sigfactory.AttributeRead"]
observations = {}
columns.permutation.each do |projection|
  columns.permutation.each do |writes|
    [nil, 7, 8].repeated_permutation(3) do |values|
      assignments = columns.zip(values).to_h.compact
      row = Sample.select(:id, *projection).find(id)
      writes.each { |key| row[key] = assignments[key] if assignments.key?(key) }
      raise unless row.changed? == values.include?(8)
      # Record the marks only after the unconditional reads in this arm.
      reread = Sample.select(:id, *projection).find(id)
      writes.each { |key| reread[key] = assignments[key] if assignments.key?(key) }
      reread.changed?
      columns.each { reread[_1] }
      after = reread.accessed_fields
      marks = row.accessed_fields
      columns.each do |target|
        before = projection.take_while { _1 != target }.map { assignments[_1] == 8 }
        marked = marks.include?(target.to_s)
        key = [projection, values, target]
        raise "write order mattered" if observations.fetch(key, marked) != marked
        observations[key] = marked
        lines << "#guard scan #{assignments.key?(target)} false #{before} == #{marked}"
        lines << "#guard callerMark true #{assignments.key?(target)} false #{before} == #{after.include?(target.to_s)}"
      end
    end
  end
end
groups = observations.group_by { |(_, values, target), _| [values, target] }
changed = groups.count { |_, pairs| pairs.map(&:last).uniq.size > 1 }
SelectorReplay.verify(lines.uniq)
puts "#{lines.size - 2} field observations, #{changed}/#{groups.size} projection-sensitive groups"
