# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("string_exclusion", application: false, plan: :required) do |check|
  require "active_support/core_ext/string/exclude"
  converted = Object.new
  def converted.to_str = "gone"
  results = check.observing do
    ["ell", "ell!", "", converted].map do |part|
      result = "hello".exclude?(part) { raise "unexpected yield" }
      check.holds("a boolean") { true.equal?(result) || false.equal?(result) }
      result.to_s
    end
  end
  check.saw(results:)
end
