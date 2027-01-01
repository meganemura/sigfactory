# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class ConstantStubs < Contract
    about "The value of a temporary constant's block survives restoring or removing the constant."
    stands_on "activesupport", "lib/active_support/testing/constant_stubbing.rb" => [
      "ActiveSupport::Testing::ConstantStubbing#stub_const: if exists",
      "ActiveSupport::Testing::ConstantStubbing#stub_const: yield",
      "ActiveSupport::Testing::ConstantStubbing#stub_const: mod.const_set(constant, old_value)",
      "ActiveSupport::Testing::ConstantStubbing#stub_const: mod.send(:remove_const, constant)"
    ]
    at_run_time "the previous binding", free: "both branches yield without arguments and the cleanup value is discarded"
    observed_by "constant_stubs_conformance"

    # A forwarded block may be nil. Without a block yield cannot return.
    TYPE = "[A] (untyped, untyped, untyped, ?exists: untyped) ?{ () -> A } -> A"
    gives "ActiveSupport::Testing::ConstantStubbing#stub_const", TYPE, by: "ActiveSupport::Testing::ConstantStubbing#stub_const"

    SEEN = { "restore" => %w[same same same], "remove" => %w[same same same] }.freeze

    def self.write(page)
      page.observed(results: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      rows = report.fetch("observations").fetch("results")
      values = SEEN.keys.map { |key| lean.list(rows.fetch(key).map { lean.string(_1) }) }
      lean.decide "agrees", *values, lean.string(gives.fetch(0).fetch(:type)),
        about: "The block value survives either cleanup, even for nil and false."
    end

    def self.examples(_probe, _report) = nil
  end
end
