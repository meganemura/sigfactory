# frozen_string_literal: true

# Calls each method of the contract on each kind of number, with each kind of
# other operand, in a zone and across a change of its clock, and sends a
# Duration each name that the gem declares. It puts back the zone and the
# default it found.

require_relative "../../../conformance"

Contracts::Conformance.run("durations", plan: :required) do |check|
  require "active_support/all"
  # Reflect runs inside an app's process, so it loads nothing the shop
  # lacks.
  require File.expand_path("../../../../../lib/sigfactory/reflect", __dir__)

  units = ->(names) { names.flat_map { [_1, "#{_1}s"] } }
  given = units.(%w[second minute hour day week fortnight]).map { ["Numeric", _1] } + units.(%w[month year]).map { ["Integer", _1] } +
    %w[+ - * % -@ to_i ago until before since from_now after].map { ["ActiveSupport::Duration", _1] }
  name = ->(value) { Module.instance_method(:name).bind_call(Kernel.instance_method(:class).bind_call(value)) }
  numbers = [0, 1, -3, 10**20, 1.5, 0.0, Rational(1, 3), BigDecimal("2.5")]
  classes = Hash.new { |all, method| all[method] = [] }
  own = ActiveSupport::IsolatedExecutionState[:time_zone]
  default = Time.zone_default
  lengths = [1, 1.5].flat_map { |count| %w[seconds minutes hours days weeks fortnights].map { count.public_send(_1) } } +
    [0.minutes, 2.months, 1.year, 1.month + 3.days - 2.hours, -1.day]
  check.observing do
    given.each do |owner, method|
      key = "#{owner}##{method}"
      case owner
      when "Numeric", "Integer"
        (owner == "Integer" ? numbers.grep(Integer) : numbers).each { classes[key] |= [name.(_1.public_send(method))] }
      else
        lengths.each do |length|
          if %w[-@ to_i].include?(method) then classes[key] |= [name.(length.public_send(method))]
          elsif %w[+ - * %].include?(method)
            [2, 0.5, Rational(1, 3), 90.seconds, 1.month].each { classes[key] |= [name.(length.public_send(method, _1))] }
          else
            Time.zone_default = Time.find_zone!("UTC")
            [nil, "America/New_York", "Asia/Tokyo"].each do |zone|
              Time.zone = zone
              classes[key] |= [name.(length.public_send(method))]
            end
          end
        end
      end
    end
  ensure
    ActiveSupport::IsolatedExecutionState[:time_zone] = own
    Time.zone_default = default
  end
  check.holds("an operand that is no number raises") do
    [:*, :%].all? do |sign|
      5.minutes.public_send(sign, "a")
      false
    rescue TypeError
      true
    end
  end
  # The checker's own signatures name a number for these.
  check.holds("a number hands a Duration to its coerce") { [60 * 5.minutes, 5 - 1.minute, 2.0 * 1.day, 7 % 1.minute].all? { ActiveSupport::Duration === _1 } }

  sent = nil
  number = Class.new(BasicObject) do
    define_method(:==) { |other| other != 0 }
    define_method(:method_missing) do |message, *arguments, **options, &block|
      sent = [message, arguments, options, block]
      :answered
    end
    define_method(:public_send) { |message, *arguments, **options, &block| method_missing(message, *arguments, **options, &block) }
  end.new
  duration = ActiveSupport::Duration.new(number, {}, false)
  names = Sigfactory::Reflect.expansions(nil, ["forwarded_number_methods"]).fetch("forwarded_number_methods").map { _1.fetch("statement").to_sym }
  forwarded = check.observing do
    each = names.all? do |message|
      block = proc {}
      duration.public_send(message, 1, by: 2, &block) == :answered && sent == [message, [1], { by: 2 }, block]
    end
    public_names = Integer.public_instance_methods | Float.public_instance_methods
    { sent: names.any? && each, complete: (public_names - names).all? { ActiveSupport::Duration.public_method_defined?(_1) } }
  end
  check.saw(classes:, forwarded:)
end
