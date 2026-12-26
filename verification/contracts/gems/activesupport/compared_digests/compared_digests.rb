# frozen_string_literal: true

# The contract of ActiveSupport::SecurityUtils: secure_compare and
# fixed_length_secure_compare give true or false. README.md beside this
# file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; compared_digests_conformance.rb calls
# them.

require_relative "../../../contract"

module Contracts
  class ComparedDigests < Contract
    about "ActiveSupport::SecurityUtils.secure_compare and fixed_length_secure_compare of two Strings give true or false."

    FIXED = "ActiveSupport::SecurityUtils#fixed_length_secure_compare"
    COMPARE = "ActiveSupport::SecurityUtils#secure_compare"
    stands_on "activesupport", "lib/active_support/security_utils.rb" => [
      "ActiveSupport::SecurityUtils#fixed_length_secure_compare: OpenSSL.fixed_length_secure_compare(a, b)", "ActiveSupport::SecurityUtils#fixed_length_secure_compare@1: res == 0",
      "ActiveSupport::SecurityUtils#secure_compare: a.bytesize == b.bytesize && fixed_length_secure_compare(a, b)"
    ]
    at_run_time "OpenSSL.fixed_length_secure_compare", assumed: "OpenSSL.fixed_length_secure_compare is the one of Ruby's openssl, which gives true or false"
    observed_by "compared_digests_conformance"

    COMPARED = "(::String a, ::String b) -> bool"
    gives "ActiveSupport::SecurityUtils::<<self#secure_compare", COMPARED, by: [COMPARE, FIXED], calls: [FIXED], kept_names: ["fixed_length_secure_compare"], core: ["String#bytesize"]

    # What each pair of texts gave, by the method.
    SEEN = { "compared" => %w[true false false true], "fixed" => %w[true false raised true] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      value = ->(given) { { "true" => "(some true)", "false" => "(some false)" }.fetch(given, "none") }
      lean.decide "agrees", lean.list(seen.fetch("compared").map(&value)), lean.list(seen.fetch("fixed").map(&value)),
        about: "Each pair gave the answer that the model gives it."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Digests\n  def secure_compare: #{COMPARED}\nend\n")
      probe.accepts "digests.secure_compare(\"a\", \"b\")", digests: "::Digests", as: "bool"
      probe.refuses "digests.secure_compare(\"a\", \"b\")", digests: "::Digests", as: "::String"

    end
  end
end
