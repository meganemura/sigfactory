# frozen_string_literal: true

# The contract of the keys of attachment_reflections: the name of each
# has_one_attached and has_many_attached some Active Record class of the
# booted app declares, as a String. README.md beside this file says what
# it stands on.
#
# Boundary: this file reads what the conformance saw and writes
# signatures. It loads no gem of the application;
# attachment_names_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class AttachmentNames < Contract
    about "The keys of attachment_reflections on an Active Record class or record: the name of an attachment some class of the booted app declares, as a String."

    stands_on "activestorage",
      "lib/active_storage/reflection.rb" => [
        "ActiveStorage::Reflection::ReflectionExtension#add_attachment_reflection: model.attachment_reflections = model.attachment_reflections.merge(name.to_s => reflection)"
      ],
      "lib/active_storage/attached/model.rb" => [
        "ActiveStorage::Attached::Model#has_one_attached: ActiveRecord::Reflection.add_attachment_reflection(self, name, reflection)",
        "ActiveStorage::Attached::Model#has_many_attached: ActiveRecord::Reflection.add_attachment_reflection(self, name, reflection)"
      ]
    stands_on "activesupport",
      "lib/active_support/core_ext/class/attribute.rb" => [
        "Class#class_attribute: ::ActiveSupport::ClassAttribute.redefine(self, name, namespaced_name, default)",
        'Class#class_attribute: class_methods << "def #{name}; #{namespaced_name}; end"',
        'Class#class_attribute: class_methods << "def #{name}=(value); self.#{namespaced_name} = value; end"',
        'Class#class_attribute: self.class.#{name}'
      ],
      "lib/active_support/class_attribute.rb" => [
        "ActiveSupport::ClassAttribute::<<self#redefine: redefine_method(owner.singleton_class, namespaced_name, private: true) { value }",
        "ActiveSupport::ClassAttribute::<<self#redefine: value = new_value",
        "ActiveSupport::ClassAttribute::<<self#redefine: ::ActiveSupport::ClassAttribute.redefine(self, name, namespaced_name, new_value)"
      ]
    at_run_time "the attachments of the app's classes", guarded: "the booted app lists the keys of attachment_reflections on Active Record's base " \
      "and every class below it (the attachment_names values), where every reader of attachment_reflections in the process is the class " \
      "attribute's own; where some class declares none, or another reader answers the name, the reader keeps the skeleton's type"
    at_run_time "the writes of attachment_reflections after the boot", assumed: "the app and its gems declare attachments and write " \
      "attachment_reflections only while the app boots, so the keys the booted app lists are every key; a use of the names that reads " \
      "the checked code (SIGFACTORY_ATTACHMENT_SENDS) asks it on each run for any write of its own in a method or a block and settles nothing there"
    observed_by "attachment_names_conformance"
    assumes "no code changes the hash attachment_reflections gives in place"

    BY = [
      "ActiveStorage::Reflection::ReflectionExtension#add_attachment_reflection", "ActiveStorage::Attached::Model#has_one_attached",
      "ActiveStorage::Attached::Model#has_many_attached", "Class#class_attribute", "ActiveSupport::ClassAttribute::<<self#redefine"
    ].freeze
    STATEMENT = "class_attribute :attachment_reflections, instance_writer: false, default: {}"
    TYPE = "() -> ::Hash[%{names}, untyped]"

    # The reader class_attribute writes on Active Record's base gives the
    # hash the class attribute of the record's class holds, and the class
    # reader the hash of its class or of the nearest class above that
    # wrote one. Each write is Active Storage's merge of one name, made a
    # String, into the hash it read, so the keys of any class are names
    # the booted app lists.
    gives "ActiveRecord::Base#attachment_reflections", TYPE, by: BY, defined_by: STATEMENT, shape: "()",
      expands: "attachment_names", closed: true
    gives "ActiveRecord::Base::<<self#attachment_reflections", TYPE, by: BY, defined_by: STATEMENT, shape: "()",
      expands: "attachment_names", closed: true

    # The names the conformance's classes declare, and what it must see:
    # the keys of each class and record it read, joined by commas, in the
    # order Active Storage merged them.
    NAMES = %w[label photos cover].freeze
    KEYS = { "parcel" => "label,photos", "crate" => "label,photos,cover", "parent" => "label,photos", "record" => "label,photos" }.freeze
    SEEN = { "keys" => KEYS }.freeze

    # Lean holds the keys the conformance saw to the names its classes
    # declared. A row the conformance did not hand over stops here.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("keys")
      lean.decide "agrees", lean.words(NAMES), lean.list(KEYS.keys.map { lean.words(seen.fetch(_1).split(",")) }),
        about: "Each key of attachment_reflections the conformance read is a name its classes declared."
    end

    def self.write(page)
      page.observed(**SEEN)
    end

    def self.examples(probe, _report)
      probe.with(ruby: "class AttachedParcel\nend\n",
        rbs: "class AttachedParcel\n  def attachment_reflections: #{format(TYPE, names: '"label" | "photos"')}\nend\n")
      probe.accepts "parcel.attachment_reflections", parcel: "::AttachedParcel", as: '::Hash["label" | "photos", untyped]'
      probe.refuses "parcel.attachment_reflections", parcel: "::AttachedParcel", as: '::Hash["cover", untyped]'
    end
  end
end
