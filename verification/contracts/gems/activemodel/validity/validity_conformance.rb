# frozen_string_literal: true

# Asks valid? and invalid? of objects and records of its own, with
# validations that pass and fail and callbacks that halt, never yield, and
# add an error after, and hands the contract the answers. It loads no
# application.

require_relative "../../../conformance"

Contracts::Conformance.run("validity", application: false, plan: :required) do |check|
  require "active_record"

  ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
  ActiveRecord::Base.with_connection { |connection| connection.create_table(:sigfactory_validity_records) { _1.string :note } }

  # Each way through the callbacks, with what it puts on the class. The
  # callbacks give nil, which valid? gives only where one never yields.
  ways = {
    "no error" => ->(_) {},
    "an error" => ->(klass) { klass.validate { errors.add(:base, "wrong") } },
    "a halt" => ->(klass) { klass.before_validation { throw :abort } },
    "no yield" => ->(klass) { klass.set_callback(:validation, :around) { |_object, _block| nil } },
    "an error after" => ->(klass) { klass.after_validation { errors.add(:base, "late") } }
  }
  object = lambda do |way, callbacks|
    Class.new do
      include ActiveModel::Validations
      if callbacks
        include ActiveModel::Validations::Callbacks
        set_callback(:validation, :around) { |_object, block| block.call; nil } unless way == "no yield"
      end
      def self.name = "Parcel"
      ways.fetch(way).call(self)
    end.new
  end
  record = lambda do |way|
    Class.new(ActiveRecord::Base) do
      self.table_name = "sigfactory_validity_records"
      def self.name = "ParcelRecord"
      ways.fetch(way).call(self)
    end.new
  end
  answers = ->(value) { [value.valid?, value.invalid?] }

  check.holds("valid? and invalid? are the ones of the libraries") do
    one = object.("no error", true)
    row = record.("no error")
    [one.method(:valid?), one.method(:invalid?), row.method(:invalid?)].all? { _1.owner == ActiveModel::Validations } && row.method(:valid?).owner == ActiveRecord::Validations
  end
  check.holds("the errors of an object hand empty? to an Array") { object.("no error", false).errors.empty?.equal?(true) }
  given = check.observing do
    check.holds("valid? takes a context") { object.("no error", true).valid?(:shipping) && record.("no error").valid?(%i[create shipping]) }
    {
      "object" => ["no error", "an error"].to_h { [_1, answers.(object.(_1, false))] },
      "object with callbacks" => ["no error", "an error", "a halt", "no yield"].to_h { [_1, answers.(object.(_1, true))] },
      "record" => ways.keys.to_h { [_1, answers.(record.(_1))] }
    }
  end
  check.saw(given:)
end
