# frozen_string_literal: true

# Refuses a connection on an object of its own that mixes in the method,
# with a logger that writes and with one that fails, and hands the
# contract how each call ended. It loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("rejected_connections", application: false, plan: :required) do |check|
  require "action_cable"
  require "logger"

  connection = Struct.new(:logger) { include ActionCable::Connection::Authorization }
  failing = Object.new.tap { |logger| def logger.error(_) = raise("the logger failed") }
  ended = lambda do |logger, error|
    check.observing { connection.new(logger).reject_unauthorized_connection }
    "returned"
  rescue error
    "raised"
  end
  check.saw(ends: { "with_a_logger" => ended.(Logger.new(nil), ActionCable::Connection::Authorization::UnauthorizedError), "with_a_logger_that_fails" => ended.(failing, RuntimeError) })
end
