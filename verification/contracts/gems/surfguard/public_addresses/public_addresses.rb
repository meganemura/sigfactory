# frozen_string_literal: true

# The contract of Surfguard's answers: the public addresses of a host are
# a list of Strings, and whether an address is refused is true or false.
# README.md beside this file says what it stands on.
#
# Boundary: the pipeline writes no signature from it. Only the gem does,
# where the booted app holds the reviewed bodies.

require_relative "../../../contract"

module Contracts
  class PublicAddresses < Contract
    about "Surfguard gives the public addresses of a host as Strings, and says true or false of one address or one URL."

    stands_on "surfguard", "lib/surfguard.rb" => [
      "Surfguard#resolve_public_ips: (ipv4 + ipv6).map { |ip| ip.to_s.freeze }.freeze",
      "Surfguard#resolve_public_ip: addresses.first.to_s.freeze",
      "Surfguard#resolvable_public_ip?: addresses.none? { |ip| blocked_address?(ip, policy: policy) }",
      "Surfguard#blocked_address?: disallowed_ipv6?(ipaddr)",
      "Surfguard#disallowed_ipv4?: ip.private? || ip.loopback? || ip.link_local? ||",
      "Surfguard#disallowed_ipv6?: IANA_ALLOCATED_IPV6_UNICAST.none? { |range| range.include?(ip) }",
      "Surfguard#resolve: normalize_answers(raw)",
      "Surfguard#normalize_answers: ip = normalize_resolver_answer(answer)",
      "Surfguard#normalize_resolver_answer: normalize_ip(answer)",
      "Surfguard#normalize_ip: ip.freeze",
      "Surfguard#copy_ipaddr: IPAddr.new(integer, canonical_family).mask(prefix)"
    ]
    at_run_time "the addresses the resolver gives", free: "each answer is a String or an IPAddr or raises, and the code makes a new IPAddr of it before it is given back"
    at_run_time "Surfguard's lists of ranges", free: "they decide which address is left out, and never the class of what is given"
    observed_by "public_addresses_conformance", on: :archives
    assumes "no file of the application gives the methods that this contract reads, or Ruby's IPAddr, another body"

    ADDRESS = ["Surfguard#normalize_ip", "Surfguard#copy_ipaddr"].freeze
    RESOLVED = ["Surfguard#resolve", "Surfguard#normalize_answers", "Surfguard#normalize_resolver_answer", *ADDRESS].freeze
    REFUSED = ["Surfguard#blocked_address?", "Surfguard#disallowed_ipv4?", "Surfguard#disallowed_ipv6?", *ADDRESS].freeze

    LIST = "(untyped host, ?policy: untyped) -> ::Array[::String]"
    ONE = "(untyped url, ?policy: untyped) -> ::String?"
    ANSWER = "(untyped url, ?policy: untyped) -> bool"
    BLOCKED = "(untyped ip, ?policy: untyped) -> bool"

    gives "Surfguard#resolve_public_ips", LIST, by: ["Surfguard#resolve_public_ips", *RESOLVED]
    gives "Surfguard#resolve_public_ip", ONE, by: ["Surfguard#resolve_public_ip", *RESOLVED]
    gives "Surfguard#resolvable_public_ip?", ANSWER, by: ["Surfguard#resolvable_public_ip?", *RESOLVED]
    gives "Surfguard#blocked_address?", BLOCKED, by: REFUSED

    # What the conformance must see for each kind of host and address.
    LISTS = { "public" => ["String"], "both families" => %w[String String], "private" => [], "malformed" => [] }.freeze
    ONES = { "public" => "String", "private" => "nil", "malformed" => "nil" }.freeze
    ANSWERS = { "public" => "true", "private" => "false", "malformed" => "false" }.freeze
    REFUSALS = { "public" => "false", "public v6" => "false", "private" => "true", "private v6" => "true", "mapped" => "true",
                 "translated" => "false", "translated private" => "true", "special use" => "true", "network" => "true", "no address" => "true" }.freeze
    SEEN = { "lists" => LISTS, "ones" => ONES, "answers" => ANSWERS, "refusals" => REFUSALS }.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # Lean decides what the conformance saw: a list holds Strings alone,
    # and an answer is true or false.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "listsAgree", lean.list(seen.fetch("lists").values.map { |given| lean.list(given.map { kind(_1) }) }), about: "Each list of addresses held Strings alone."
      lean.decide "answersAgree", lean.list([*seen.fetch("answers").values, *seen.fetch("refusals").values].map { kind(_1) }), about: "Each answer was true or false."
    end

    KINDS = { "String" => ".text", "true" => ".truth", "false" => ".truth" }.freeze
    private_constant :KINDS

    def self.kind(given) = KINDS.fetch(given, ".other")

    def self.examples(probe, _report)
      probe.with(ruby: "module Harbor\nend\n", rbs: "module Harbor\n  def self.ips: #{LIST}\n  def self.blocked?: #{BLOCKED}\nend\n")
      probe.accepts 'Harbor.ips("example.com")', as: "::Array[::String]"
      probe.refuses 'Harbor.ips("example.com")', as: "::Array[::Integer]"
      probe.accepts 'Harbor.blocked?("10.0.0.1", policy: :default)', as: "bool"
      probe.refuses 'Harbor.blocked?("10.0.0.1")', as: "::String"
    end
  end
end
