# frozen_string_literal: true

# The contract of has_secure_password and authenticate: the methods and
# the checks that a model gains, and whether a password lets one in.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type:
# ../../activerecord/password_finders covers authenticate_by. It loads no
# gem; secure_passwords_conformance.rb runs the methods.

require_relative "../../../contract"

module Contracts
  class SecurePasswords < Contract
    about "authenticate gives the record for its own password and false for any other or where none was set; an empty text leaves the password as it was, nil takes it away, and the checks that it adds pass for a record with a digest and a password that is blank or has at most 72 bytes and that its confirmation repeats, where no password_challenge was given."
    after "password_finders"

    stands_on "activemodel",
      "lib/active_model/secure_password.rb" => [
        'ActiveModel::SecurePassword::ClassMethods#has_secure_password: def self.find_by_#{attribute}_reset_token(token)',
        "ActiveModel::SecurePassword::ClassMethods#has_secure_password: validates_confirmation_of attribute, allow_nil: true",
        "ActiveModel::SecurePassword::InstanceMethodsOnActivation#initialize: attribute_digest.present? && BCrypt::Password.new(attribute_digest).is_password?(unencrypted_password) && self",
        "ActiveModel::SecurePassword::InstanceMethodsOnActivation#initialize: alias_method :authenticate, :authenticate_password if attribute == :password"
      ]
    at_run_time "the digest of a record", free: "the model takes the password that it was made of, or none"
    at_run_time "bcrypt", assumed: "a digest answers is_password? with true for the text that it was made of and with false for any other, where both have at most 72 bytes and no null byte, for which it raises; a digest of the conformance's own stands for it, since the bundle may not hold it"
    observed_by "secure_passwords_conformance"

    # By what was assigned to password in order, and what to its
    # confirmation: what authenticate gave for the right text, another one,
    # and an empty one, and whether the record was valid.
    ASSIGNED = {
      "nothing" => [[], nil], "a password" => [%w[right], nil], "a password, then an empty text" => [%w[right empty], nil], "a password, then nil" => [["right", nil], nil],
      "an empty text" => [%w[empty], nil], "another password last" => [%w[right wrong], nil], "one that is too long" => [%w[long], nil],
      "one that its confirmation repeats" => [%w[right], "right"], "one with another confirmation" => [%w[right], "wrong"], "one with an empty confirmation" => [%w[right], "empty"]
    }.freeze
    SEEN = {
      results: {
        "defines" => { "password" => %w[authenticate authenticate_password password password= password_challenge password_challenge= password_confirmation password_confirmation= password_reset_token password_salt],
          "recovery" => %w[authenticate_recovery recovery recovery= recovery_challenge recovery_challenge= recovery_confirmation recovery_confirmation= recovery_reset_token recovery_salt] },
        "assigned" => {
          "nothing" => [%w[false false false], false], "a password" => [%w[record false false], true], "a password, then an empty text" => [%w[record false false], true],
          "a password, then nil" => [%w[false false false], false], "an empty text" => [%w[false false false], false], "another password last" => [%w[false record false], true],
          "one that is too long" => [%w[false false false], false], "one that its confirmation repeats" => [%w[record false false], true],
          "one with another confirmation" => [%w[record false false], false], "one with an empty confirmation" => [%w[record false false], false]
        }
      }
    }.freeze
    # A value that is neither, as true or nil, is no answer of authenticate.
    ANSWERS = { "record" => true, "false" => false }.freeze
    VALID = { true => true, false => false }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      assigned = results.fetch("assigned")
      rows = ASSIGNED.map do |name, (given, confirmation)|
        gave, valid = assigned.fetch(name)
        lean.tuple(lean.list(given.map { text(_1) }), text(confirmation), lean.tuple(lean.list(gave.map { |seen| ANSWERS.fetch(seen) }), VALID.fetch(valid)))
      end
      lean.decide "agrees", lean.list(rows), about: "authenticate gave the record for the password that was set last, and the record was valid as the model says."
      plain = results.fetch("defines").fetch("recovery").map { _1.gsub("recovery", "password") }
      lean.decide "aliased", lean.words(results.fetch("defines").fetch("password")), lean.words(plain), about: "password alone has authenticate beside the methods that every attribute gets."
    end

    def self.text(word) = word ? "(some .#{word})" : "none"
    private_class_method :text

    def self.examples(_probe, _report) = nil
  end
end
