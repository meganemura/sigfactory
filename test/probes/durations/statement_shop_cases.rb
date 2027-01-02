# frozen_string_literal: true

# A length of time that meets a local of a block in a class body, as the tests
# of a class write it: the statement alone is held. Each form hands the value
# to a box, whose parameter must hold the time with a zone or say nothing. The
# same form with a number in place of the length is its control: there the
# parameter is a Date. What a list, a hash or a struct gives back in a later
# statement has no type in either, so `test/duration_sums_test.rb` asks for
# those lines.
# name => the statement, with LENGTH for what it adds
ZONED = "Instance[%w[ActiveSupport::TimeWithZone DateAndTime::Compatibility Comparable Object ActiveSupport::Tryable Kernel BasicObject]]"
FORMS = {
  "through a local" => "day = Date.today + LENGTH\n    Box.new(day)",
  "through two locals" => "day = Date.today + LENGTH\n    other = day\n    Box.new(other)",
  "through a list" => "days = [Date.today + LENGTH]\n    Box.new(days.fetch(0))",
  "through a block's parameter" => "[Date.today + LENGTH].each { |day| Box.new(day) }",
  "through a multiple write" => "one, day = [1, Date.today + LENGTH]\n    Box.new(day)",
  "through a loop" => "for day in [Date.today + LENGTH] do Box.new(day) end",
  "through a chain" => "day = Date.today + LENGTH\n    day.then { |one| Box.new(one) }",
  "under a condition" => "day = Date.today\n    day = Date.today + LENGTH if day\n    Box.new(day)",
  "added in place" => "day = Date.today\n    day += LENGTH\n    Box.new(day)",
  "through a method" => "day = Date.today + LENGTH\n    Box.new(Hold.same(day))",
  "beside another statement" => "day = Date.today + LENGTH\n    day.to_s\n  end\n\n  note do\n    Box.new(Date.today)"
}.freeze
LOGS = FORMS.flat_map { |name, body| [[name, body, "1.hour"], ["#{name}, a number", body, "1"]] }.each_with_index.to_a.freeze
SHOP = {
  "write" => LOGS.to_h do |(_, body, length), at|
    ["app/models/log#{at}.rb", <<~RUBY]
      class Log#{at}
        class Box
          def initialize(value) = @value = value
        end

        class Hold
          attr_accessor :day

          def self.same(day) = day
        end

        def self.note(&block) = instance_exec(&block)

        note do
          #{body.sub("LENGTH", length).gsub("\n", "\n  ")}
        end
      end
    RUBY
  end
}.freeze
CASES = LOGS.map { |(name, _, length), at| [name, nil, length == "1" || name.start_with?("beside") ? "Date.today" : ZONED, "Log#{at}::Box#initialize(value)"] }.freeze
