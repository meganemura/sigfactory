# frozen_string_literal: true

class RelayTarget
  private def keep(value) = value
end

target = RelayTarget.new
raise unless target.public_send(:send, :keep, "s") == "s"
raise unless target.public_method(:send).call(:keep, "s") == "s"
raise unless target.public_send(:method, :keep).call("s") == "s"
raise unless target.method(:send).to_proc.call(:keep, "s") == "s"
begin
  target.send(:keep)
  raise "missing argument accepted"
rescue ArgumentError
  # A direct, empty tail cannot bind the required parameter.
end
