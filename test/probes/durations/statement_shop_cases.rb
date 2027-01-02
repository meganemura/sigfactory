# frozen_string_literal: true

# A length of time that meets a local of a block in a class body, as the tests
# of a class write it: the statement alone is held, unless it hands the value
# to an object that stays. Each box gets the value in a later statement, and
# the type of its parameter must hold it or say nothing.
# name => [the statement with the length, what the later one reads, value (the time)]
ZONED = "Instance[%w[ActiveSupport::TimeWithZone DateAndTime::Compatibility Comparable Object ActiveSupport::Tryable Kernel BasicObject]]"
FORMS = {
  "pushed from a local" => ["day = Date.today + 1.hour\n    DAYS << day", "DAYS.last"],
  "pushed through two locals" => ["day = Date.today + 1.hour\n    days = [day]\n    DAYS.concat(days)", "DAYS.last"],
  "pushed through a hash" => ["row = { at: Date.today + 1.hour }\n    DAYS.push(row[:at])", "DAYS.last"],
  "pushed through a multiple write" => ["_, day = [1, Date.today + 1.hour]\n    DAYS.push(day)", "DAYS.last"],
  "pushed through a block's parameter" => ["[Date.today + 1.hour].each { |day| DAYS.push(day) }", "DAYS.last"],
  "pushed through a pattern" => ["case { at: Date.today + 1.hour }\n    in { at: day } then DAYS.push(day)\n    end", "DAYS.last"],
  "pushed through a loop" => ["for day in [Date.today + 1.hour] do DAYS.push(day) end", "DAYS.last"],
  "pushed through another name of the list" => ["days = DAYS\n    day = Date.today + 1.hour\n    days << day", "DAYS.last"],
  "pushed through a lambda" => ["keep = ->(day) { DAYS << day }\n    keep.call(Date.today + 1.hour)", "DAYS.last"],
  "pushed through a chain" => ["day = Date.today + 1.hour\n    day.then { |one| DAYS << one }", "DAYS.last"],
  "written under a key" => ["day = Date.today + 1.hour\n    ROWS[:at] = day", "ROWS[:at]"],
  "written under a key of a list's element" => ["day = Date.today + 1.hour\n    TABLES.first[:at] = day", "TABLES.first[:at]"],
  "kept in a variable" => ["day = Date.today + 1.hour\n    @day = day", "@day"],
  "kept in a variable by ||=" => ["day = Date.today + 1.hour\n    @day ||= day", "@day"],
  "kept through a method of the class" => ["day = Date.today + 1.hour\n    keep(day)", "@day"],
  "kept by a writer" => ["day = Date.today + 1.hour\n    self.day = day", "@day"],
  "added in place" => ["day = Date.today\n    day += 1.hour\n    DAYS << day", "DAYS.last"],
  "kept by a struct" => ["day = Date.today + 1.hour\n    HOLD.day = day", "HOLD.day"],
  "kept by an object of its own" => ["shelf = SHELVES.first\n    shelf.day = Date.today + 1.hour", "SHELVES.first.day"],
  "another statement (right)" => ["day = Date.today + 1.hour\n    day.to_s", "DAYS.size", "1"]
}.freeze
SHOP = {
  "write" => FORMS.values.each_with_index.to_h do |(body, read, _), at|
    ["app/models/log#{at}.rb", <<~RUBY]
      class Log#{at}
        DAYS = [Date.today]
        ROWS = { at: Date.today }
        TABLES = [{ at: Date.today }]
        BOXES = []
        Hold = Struct.new(:day)
        HOLD = Hold.new(Date.today)
        SHELVES = [Hold.new(Date.today)]

        class Box
          def initialize(value) = @value = value
        end

        class << self
          attr_writer :day

          def note(&block) = instance_exec(&block)
          def keep(day) = @day = day
        end

        note do
          #{body}
        end

        note do
          Box.new(#{read})
        end
      end
    RUBY
  end
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, value)), at| [name, nil, value || ZONED, "Log#{at}::Box#initialize(value)"] }.freeze
