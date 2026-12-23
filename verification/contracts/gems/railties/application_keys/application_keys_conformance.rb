# frozen_string_literal: true

# Reads the key generator, two keys, and the verifiers of an application of
# its own, each twice. It hands the contract the class of each and whether
# the second read gave the same object. It also writes a value to the table
# of the verifiers, which the table gives back, which is why a call of
# message_verifiers in an app takes the type of message_verifier away.

require_relative "../../../conformance"

Contracts::Conformance.run("application_keys", plan: :required) do |check|
  require "rails"

  application = Class.new(Rails::Application) { def secret_key_base = "s" * 64 }.allocate
  application.instance_variable_set(:@key_generators, {})
  application.instance_variable_set(:@message_verifiers, nil)
  twice = lambda do |&read|
    first = read.()
    [first.class.name, first.equal?(read.())]
  end

  check.observing do
    # The verifiers of Rails main take the secret of the booted
    # application, so they are read from it where the bundle has one.
    verifying = Rails.application || application
    verifying.message_verifiers[:sigfactory_written] = 7
    verifying.message_verifiers.instance_variable_get(:@codecs).delete("sigfactory_rotated")
    check.saw(
      generator: twice.() { application.key_generator },
      key: twice.() { application.key_generator.generate_key("labels") },
      sized: twice.() { application.key_generator.generate_key("labels", 32) },
      verifier: twice.() { verifying.message_verifier(:sigfactory_labels) },
      rotated: twice.() { verifying.message_verifier("sigfactory_rotated") },
      written: twice.() { verifying.message_verifier(:sigfactory_written) }
    )
    check.holds("a caching generator gives what the generator it holds gives") do
      ActiveSupport::CachingKeyGenerator.new(Class.new { def generate_key(*) = 7 }.new).generate_key("labels") == 7
    end
  ensure
    verifying.message_verifiers.instance_variable_get(:@codecs).delete_if { |name, _| name.to_s.start_with?("sigfactory_") }
  end
end
