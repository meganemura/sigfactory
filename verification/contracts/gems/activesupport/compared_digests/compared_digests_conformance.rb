# frozen_string_literal: true

# Compares pairs of texts that are equal, of one length, of two lengths,
# and empty.
#
# Boundary: it calls the two methods and touches no file.

require_relative "../../../conformance"

Contracts::Conformance.run("compared_digests", application: false, plan: :required) do |check|
  require "openssl"
  require "active_support"
  require "active_support/security_utils"

  pairs = [%w[paid paid], %w[paid pain], %w[paid pay], ["", ""]]
  answer = lambda do |name, pair|
    given = ActiveSupport::SecurityUtils.public_send(name, *pair)
    [true, false].include?(given) ? given.to_s : given.class.name.to_s
  rescue ArgumentError
    "raised"
  end
  compared = fixed = nil
  check.observing do
    compared = pairs.map { answer.(:secure_compare, _1) }
    fixed = pairs.map { answer.(:fixed_length_secure_compare, _1) }
  end
  check.saw(compared:, fixed:)
end
