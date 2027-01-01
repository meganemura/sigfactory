# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("cable_servers", application: false, plan: :required) do |check|
  require "action_cable"

  raise "already cached" if ActionCable.instance_variable_get(:@server)
  first = check.observing { ActionCable.server }
  second = check.observing { ActionCable.server }
  check.saw(results: [first.instance_of?(ActionCable::Server::Base) ? "server" : "other", first.equal?(second) ? "same" : "different"])
end
