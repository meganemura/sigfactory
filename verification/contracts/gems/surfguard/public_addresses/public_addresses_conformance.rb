# frozen_string_literal: true

# Asks the locked Surfguard about addresses of each kind, with a resolver
# of its own in place of the network's, and hands the contract the class
# of each answer.

require_relative "../../../conformance"

Contracts::Conformance.run("public_addresses", on: :archives) do |check|
  require "surfguard"
  names = { "public.example" => ["8.8.8.8"], "both.example" => ["2606:4700:4700::1111", "8.8.8.8"], "private.example" => ["10.0.0.1"] }
  Resolv.define_singleton_method(:getaddresses) { |name| names.fetch(name) }

  shown = ->(value) { [true, false, nil].include?(value) ? value.inspect : value.class.name }
  lists = { "public" => "public.example", "both families" => "both.example", "private" => "private.example", "malformed" => "a..b" }
    .transform_values { |host| check.observing { Surfguard.resolve_public_ips(host) }.map(&shown) }
  urls = { "public" => "https://public.example/", "private" => "https://private.example/", "malformed" => "https://[" }
  refusals = { "public" => "8.8.8.8", "public v6" => "2606:4700:4700::1111", "private" => "10.0.0.1", "private v6" => "fd00::1", "mapped" => "::ffff:8.8.8.8",
               "translated" => "64:ff9b::808:808", "translated private" => "64:ff9b::a00:1", "network" => "10.0.0.0/8", "no address" => 1 }
    .transform_values { |ip| shown.call(check.observing { Surfguard.blocked_address?(ip) }) }
  check.saw(
    lists:, refusals: refusals.merge("special use" => shown.call(Surfguard.blocked_address?("192.88.99.2", policy: :iana_special_use))),
    ones: urls.transform_values { |url| shown.call(check.observing { Surfguard.resolve_public_ip(url) }) },
    answers: urls.transform_values { |url| shown.call(check.observing { Surfguard.resolvable_public_ip?(url) }) }
  )
  check.holds("an IPAddr is an address of its own") { Surfguard.resolve_public_ips(IPAddr.new("8.8.8.8")) == ["8.8.8.8"] }
  check.holds("a policy it does not know raises") do
    Surfguard.blocked_address?("8.8.8.8", policy: :sample)
    false
  rescue ArgumentError
    true
  end
end
