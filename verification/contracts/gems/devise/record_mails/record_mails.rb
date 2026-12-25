# frozen_string_literal: true

# The contract of the class by which a record of Devise sends its own
# mails: `devise_mailer` gives the class that Devise's setting names. A
# record hands itself over first there, `devise_mailer.send(name, self)`,
# and no method of Ruby's own that defines a method, runs code, or loads a
# file takes an object that stands for no text. README.md beside this file
# says what it stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature: the gem reads such a call as one that may define a method on
# the mailer alone (Sigfactory::RecordMails). It loads no gem;
# record_mails_conformance.rb loads Devise in the target's bundle.

require_relative "../../../contract"

module Contracts
  class RecordMails < Contract
    about "The devise_mailer of a record of Devise gives the class that Devise.mailer names, and a method of that class which is handed the record first is none that defines a method elsewhere, runs code, or loads a file."

    stands_on "devise",
      "lib/devise/models/authenticatable.rb" => ["Devise::Models::Authenticatable#devise_mailer: Devise.mailer"],
      "lib/devise.rb" => ["Devise.mailer: @@mailer_ref.get", "Devise::Getter#get: @name.constantize"]
    at_run_time "Devise @@mailer_ref", guarded: "the booted app gives the class, and each text that sets it writes its name out"
    at_run_time "the to_str, to_sym, and to_path of the record", guarded: "the booted app holds none on any class with Devise's devise_mailer, and each method_missing there ahead of Rails' own hands such a name on"
    # It asks Devise for the class, and hands an object to each of the
    # methods of Ruby that take a name, a text, a path, or a module.
    observed_by "record_mails_conformance", on: :target
    assumes "no class method that a gem gives a mailer, handed a record of Devise first, defines a method on another class than the mailer, makes a helper method of its views with no word of it in the file of the method, or writes a variable that the mailers above it share, as the settings of a mailer are; and no record of Devise gives Ruby code as its to_s, which helper_method would run as part of the def it writes"

    READER = "Devise::Models::Authenticatable#devise_mailer"
    forwards READER, by: [READER, "Devise.mailer", "Devise::Getter#get"]

    # Every method of a class by which Ruby defines, mixes in, runs, sends,
    # or loads what its first argument says.
    METHODS = %w[
      define_method define_singleton_method alias_method attr attr_reader attr_writer attr_accessor remove_method undef_method module_function
      public private protected public_class_method private_class_method include prepend extend extend_object append_features prepend_features
      class_eval module_eval class_exec module_exec instance_eval instance_exec eval send public_send __send__
      method public_method instance_method public_instance_method singleton_method
      const_set const_get class_variable_set instance_variable_set autoload load require require_relative
    ].freeze
    SEEN = { "setting" => true, "refused" => METHODS.to_h { [_1, true] } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean holds what the conformance saw to the model: Devise gave the
    # class of its setting, and each method refused the object.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      refused = METHODS.map { seen.fetch("refused").fetch(_1) == true }
      lean.decide "agrees", (seen.fetch("setting") == true).to_s, lean.list(refused.map(&:to_s)),
        about: "Devise gave the class its setting names, and each method of Ruby that takes a name, a text, a path, or a module refused an object that is none."
    end

    def self.examples(_probe, _report) = nil
  end
end
