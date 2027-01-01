# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class CableServers < Contract
    about "ActionCable.server returns the cached server or a fresh one."
    stands_on "actioncable", "lib/action_cable.rb" => [
      "ActionCable#server: @server ||= ActionCable::Server::Base.new"
    ]
    at_run_time "the module function and cached server", guarded: "cable_servers checks the copy of the def and the cached instance before use"
    observed_by "cable_servers_conformance"

    gives "ActionCable::<<self#server", "() -> ::ActionCable::Server::Base", by: "ActionCable#server",
      keeps: "@server", makes: ["ActionCable::Server::Base"], closed: true, library_value: true, expands: "cable_servers"

    SEEN = %w[server same].freeze

    def self.write(page)
      page.observed(results: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("results")
      lean.decide "agrees", lean.list(rows.map { lean.string(_1) }), lean.string(gives.fetch(0).fetch(:type)),
        about: "The first call builds a server and the second returns that server."
    end

    def self.examples(_probe, _report) = nil
  end
end
