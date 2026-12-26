# frozen_string_literal: true

# Each call reaches notify without the name notify at the call site,
# or without a call the answers table would see as notify.

class GuestB; end

class DeskB
  def notify(person) = person
  def method_missing(_name, person) = notify(person)
  def respond_to_missing?(*) = true
end

got = DeskB.new.deliver(GuestB.new)
puts "method_missing: call=deliver arrived=#{got.class}"

class GuestC; end

class DeskC
  def notify(person) = person
  alias deliver notify
end

got = DeskC.new.deliver(GuestC.new)
puts "alias: call=deliver arrived=#{got.class}"

got = DeskB.new.public_send(:notify, GuestB.new)
puts "public_send: arrived=#{got.class}"

got = DeskB.new.method(:notify).call(GuestB.new)
puts "Method#call: arrived=#{got.class}"

got = DeskB.instance_method(:notify).bind_call(DeskB.new, GuestB.new)
puts "bind_call: arrived=#{got.class}"
