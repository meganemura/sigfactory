# frozen_string_literal: true

# The contract of the keys and the verifiers that Rails.application makes:
# the key generator, the String a key is, and the verifier of a name.
# README.md beside this file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types. It loads no gem; application_keys_conformance.rb loads Railties.

require_relative "../../../contract"

module Contracts
  class ApplicationKeys < Contract
    about "Rails.application.key_generator gives a caching generator whose keys are Strings, and message_verifier the verifier of a name."
    after "application_surface"

    stands_on "railties", "lib/rails/application.rb" => [
      "Rails::Application#key_generator: @key_generators[secret_key_base] ||= ActiveSupport::CachingKeyGenerator.new(",
      "Rails::Application#key_generator: ActiveSupport::KeyGenerator.new(secret_key_base, iterations: 1000)",
      "Rails::Application#message_verifiers: @message_verifiers ||=",
      "Rails::Application#message_verifiers: end.rotate_defaults",
      "Rails::Application#message_verifier: message_verifiers[verifier_name]"
    ]
    # The two forms of the caching generator differ in where the cache is: a
    # variable, or a reader of one that a frozen generator moves out.
    stands_on "activesupport",
      "lib/active_support/key_generator.rb" => [
        [["ActiveSupport::CachingKeyGenerator#generate_key: @cache_keys[args.join(\"|\")] ||= @key_generator.generate_key(*args)"],
         ["ActiveSupport::CachingKeyGenerator#generate_key: cache_keys[args.join(\"|\")] ||= @key_generator.generate_key(*args)"]],
        "ActiveSupport::KeyGenerator#generate_key: OpenSSL::PKCS5.pbkdf2_hmac(@secret, salt, @iterations, key_size, @hash_digest_class.new)",
        "ActiveSupport::CachingKeyGenerator#initialize: @key_generator = key_generator"
      ],
      "lib/active_support/message_verifiers.rb" => [
        "ActiveSupport::MessageVerifiers#build: MessageVerifier.new(secret_generator.call(salt, **secret_generator_options), **options)"
      ],
      "lib/active_support/messages/rotation_coordinator.rb" => [
        "ActiveSupport::Messages::RotationCoordinator#[]: @codecs[salt] ||= build_with_rotations(salt)",
        "ActiveSupport::Messages::RotationCoordinator#build_with_rotations: rotate_options.map { |options| build(salt.to_s, **options) }.reduce(&:fall_back_to)"
      ],
      "lib/active_support/messages/rotator.rb" => ["ActiveSupport::Messages::Rotator#fall_back_to: self"]
    at_run_time "@key_generators and @codecs", assumed: "only the application's own defs put a key generator or a verifier in the tables they keep"
    observed_by "application_keys_conformance"

    CACHING = "ActiveSupport::CachingKeyGenerator"
    VERIFIER = "ActiveSupport::MessageVerifier"
    gives "Rails::Application#key_generator", "(?untyped secret_key_base) -> ::#{CACHING}",
      by: ["Rails::Application#key_generator"], makes: CACHING, closed: true
    # A generator the app makes over an object of its own gives what that
    # object gives, so the gem takes this type away where a file of the app
    # names the class (Workspace::SPELLED).
    gives "#{CACHING}#generate_key", "(*untyped args) -> ::String",
      by: ["#{CACHING}#generate_key", "#{CACHING}#initialize", "ActiveSupport::KeyGenerator#generate_key", "Rails::Application#key_generator"], closed: true
    # message_verifiers hands out the table, which takes any object with
    # []=, so a call of it in the app takes the type away.
    gives "Rails::Application#message_verifier", "(untyped verifier_name) -> ::#{VERIFIER}",
      by: ["Rails::Application#message_verifier", "Rails::Application#message_verifiers", "ActiveSupport::MessageVerifiers#build",
           "ActiveSupport::Messages::RotationCoordinator#[]", "ActiveSupport::Messages::RotationCoordinator#build_with_rotations",
           "ActiveSupport::Messages::Rotator#fall_back_to"],
      keeps: "@message_verifiers", writers: ["message_verifiers"], calls: ["Rails::Application#message_verifiers"], makes: VERIFIER, closed: true

    # What the conformance must see: the classes, whether a second read
    # gave the same object, and what a table the app writes gives.
    SEEN = {
      "generator" => [CACHING, true], "key" => ["String", true], "sized" => ["String", true],
      "verifier" => [VERIFIER, true], "rotated" => [VERIFIER, true], "written" => ["Integer", true]
    }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      row = ->(name) { seen.fetch(name).then { |given, same| lean.tuple(lean.string(given), same ? "true" : "false") } }
      lean.decide "agrees", lean.list([CACHING, "String", "String", VERIFIER, VERIFIER].map { lean.string(_1) }),
        lean.list(%w[generator key sized verifier rotated].map(&row)), row.("written"),
        about: "Each table gave an object of the class its def makes, the same one twice, and gave back what was written to it."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def key_generator: () -> ::#{CACHING}\nend\n" \
        "module ActiveSupport\n  class CachingKeyGenerator\n    def generate_key: (*untyped args) -> ::String\n  end\nend\n")
      probe.accepts "desk.key_generator.generate_key(\"labels\", 32).bytesize", desk: "::Desk", as: "::Integer"
      probe.refuses "desk.key_generator.generate_key(\"labels\")", desk: "::Desk", as: "::Integer"
    end
  end
end
