# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("channel_rejection", application: false, plan: :required) do |check|
  require "action_cable"
  channel = ActionCable::Channel::Base.allocate
  values = check.observing do
    [channel.send(:reject), channel.send(:reject), channel.send(:reject) { raise "unexpected yield" }]
  end
  check.saw(results: values.map { true.equal?(_1) ? "true" : "other" })
end
