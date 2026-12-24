# frozen_string_literal: true

# The contract of a refused connection: reject_unauthorized_connection
# never returns, so a def that ends in it where no user was found gives
# the user alone. README.md beside this file says what it stands on.
#
# Boundary: this file names the method and its body, and nothing of the
# application. It loads no gem; rejected_connections_conformance.rb calls
# the method on an object of its own.

require_relative "../../../contract"

module Contracts
  class RejectedConnections < Contract
    about "reject_unauthorized_connection of an Action Cable connection never returns: it raises."

    METHOD = "ActionCable::Connection::Authorization#reject_unauthorized_connection"
    stands_on "actioncable", "lib/action_cable/connection/authorization.rb" => ["ActionCable::Connection::Authorization#reject_unauthorized_connection: raise UnauthorizedError"]
    at_run_time "the logger of the connection", free: "what it gives is thrown away, and an error it raises keeps the method from returning too"
    observed_by "rejected_connections_conformance"

    # Kernel#raise is private and Ruby's own. A text of the app that defines
    # another `raise` could make the method return.
    gives METHOD, "() -> bot", by: [METHOD], kept_names: ["raise"]

    SEEN = { "with_a_logger" => "raised", "with_a_logger_that_fails" => "raised" }.freeze

    def self.write(page)
      page.observed(ends: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("ends")
      lean.decide "agrees", lean.list(SEEN.keys.map { |call| lean.tag(seen.fetch(call)) }), about: "No call returned."
    end

    def self.examples(_probe, _report) = nil
  end
end
