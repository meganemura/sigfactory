# frozen_string_literal: true

# The forms of plain_cases.rb with methods of Rails and of the Shop's models, all in one booted
# shop, a class each, in the form of bin/probe. `kept` takes a value of another class by a second
# name of the list, in a method of its own, so no line of `go` spells it.
# what happens => [the way out, the value put in, what Ruby gives]
FORMS = {
  "right, the count" => ["rows.size", "1.hour", "3"],
  "a date and the last" => ["Date.new(2026, 1, 1) + rows.last", "1.hour", "Time.zone.now"],
  "a date less the last" => ["Date.new(2026, 1, 1) - rows.last", "1.hour", "Time.zone.now"],
  "a day some days on" => ["Date.new(2026, 1, 1).next_day(rows.last)", "1", "Date.new(2026, 1, 2)"],
  "a date some months on" => ["Date.new(2026, 1, 1) >> rows.last", "1", "Date.new(2026, 2, 1)"],
  "a time and the last" => ["Time.at(0) + rows.last", "1.hour", "Time.at(3600)"],
  "a time of the zone and the last" => ["Time.current + rows.last", "1.hour", "Time.current"],
  "a date's sum" => ["Date.current.advance(days: rows.last)", "1", "Date.current"],
  "a record found by the last" => ["Order.find(rows.last)", "[1, 2]", "[Order.new]"],
  "records made of the last" => ["Order.create(rows.last)", "[{}, {}]", "[Order.new]"],
  "records made of the last, or an error" => ["Order.create!(rows.last)", "[{}, {}]", "[Order.new]"],
  "a record of the last" => ["Order.new(rows.last)", "{}", "Order.new"],
  "records of the last" => ["Order.where(id: rows.last)", "2", "Order.none"],
  "a count of records" => ["Order.where(id: rows.last).count", "2", "0"],
  "a count of records by the last" => ["Order.group(rows.last).count", "\"id\"", "{ 1 => 1 }"],
  "deleted records" => ["Order.where(id: rows).delete_all", "2", "0"],
  "first records" => ["Order.first(rows.last)", "2", "[Order.new]"],
  "records taken" => ["Order.take(rows.last)", "2", "[Order.new]"],
  "a first record, by nil" => ["Order.first(rows.last)", "nil", "nil"],
  "a taken record, by nil" => ["Order.take(rows.last)", "nil", "nil"],
  "a last record, by nil" => ["Order.last(rows.last)", "nil", "nil"],
  "records of a relation, by nil" => ["Order.where(id: 1).first(rows.last)", "nil", "nil"],
  "a record destroyed by the last" => ["Order.destroy(rows.last)", "[1, 2]", "[Order.new]"],
  "a record updated by the last" => ["Order.update(rows.last, {})", "[1, 2]", "[Order.new]"],
  "picked values" => ["Order.pick(rows.last)", ":id", "1"],
  "a part of a list" => ["[1, 2].from(rows.last)", "1", "[2]"],
  "first of a list" => ["[1, 2].first(rows.last)", "1", "[1]"],
  "a list wrapped" => ["Array.wrap(rows.last)", "2", "[2]"],
  "a number shown" => ["rows.last.to_fs(:db)", "\"x\"", "\"x\""],
  "a translation" => ["I18n.t(rows.last)", "[:a, :b]", "[\"x\", \"y\"]"],
  "a sum of Rails" => ["rows.sum", "1.5", "2.5"],
  "a sum with a start" => ["rows.sum(0)", "1.5", "2.5"],
  "one if present" => ["rows.presence", "1.5", "[1.5]"],
  "the last if present" => ["rows.last.presence", "\"x\"", "\"x\""],
  "the last by try" => ["rows.try(:last)", "\"x\"", "\"x\""],
  "a list in groups" => ["rows.in_groups_of(1)", "\"x\"", "[[\"x\"]]"],
  "a list less one" => ["rows.excluding(1)", "\"x\"", "[\"x\"]"],
  "a sentence" => ["rows.to_sentence", "\"x\"", "\"x\""],
  "a list by an index" => ["rows.index_by(&:to_s)", "\"x\"", "{ \"x\" => \"x\" }"],
  "the only one" => ["rows.last(1).sole", "\"x\"", "\"x\""]
}.freeze
TEXTS = FORMS.each_with_index.to_h do |(_, (body, value, _)), at|
  ["app/services/reel#{at}.rb", <<~RUBY]
    class Reel#{at}
      def initialize = @rows = [1]

      def rows = @rows

      def kept(value)
        other = [rows].first
        other << value
      end

      def self.run = new.tap { |reel| reel.kept(#{value}) }.go

      def go
        other = [rows].first
        other.unshift(1)
        #{body}
      end
    end
  RUBY
end.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => TEXTS }.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, value)), at| [name, nil, value, "Reel#{at}#go"] }.freeze
