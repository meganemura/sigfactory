# frozen_string_literal: true

# The contract of what the writer of a belongs_to takes: an object of the
# association's class, nil, or false. For any other value it raises
# AssociationTypeMismatch before it writes anything. README.md beside this
# file says what it stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature: the gem says the class of a parameter that every run of a
# method of the app hands to such a writer. It loads no gem;
# association_writers_conformance.rb runs the writers on the bundle's own
# Active Record.

require_relative "../../../contract"

module Contracts
  class AssociationWriters < Contract
    about "The writer of a belongs_to of one class raises for a value that is no object of the class, but nil and false, and new, create, create!, assign_attributes, update, and update! hand a keyword of its name to it."

    RAISES = "ActiveRecord::Associations::Association#raise_on_type_mismatch!"

    stands_on "activerecord",
      # Rails after 8.1 writes the writer in define_accessors itself.
      "lib/active_record/associations/builder/association.rb" => [
        [
          ["ActiveRecord::Associations::Builder::Association.define_accessors: define_writers(mixin, name)",
           "ActiveRecord::Associations::Builder::Association.define_writers: association.writer(value)"],
          ["ActiveRecord::Associations::Builder::Association.define_accessors: define_writers(mixin, name)",
           "ActiveRecord::Associations::Builder::Association.define_writers: association(:\#{name}).writer(value)"],
          ["ActiveRecord::Associations::Builder::Association.define_accessors: association.writer(value)"]
        ]
      ],
      "lib/active_record/associations/singular_association.rb" => [
        "ActiveRecord::Associations::SingularAssociation#writer: replace(record)"
      ],
      "lib/active_record/associations/belongs_to_association.rb" => [
        "ActiveRecord::Associations::BelongsToAssociation#replace: raise_on_type_mismatch!(record)"
      ],
      "lib/active_record/associations/association.rb" => [
        "ActiveRecord::Associations::Association#raise_on_type_mismatch!: raise ActiveRecord::AssociationTypeMismatch, message"
      ],
      "lib/active_record/attribute_assignment.rb" => [
        "ActiveRecord::AttributeAssignment#_assign_attributes: _assign_attribute(key, v)"
      ],
      "lib/active_record/persistence.rb" => [
        "ActiveRecord::Persistence::ClassMethods#create: object = new(attributes, &block)",
        "ActiveRecord::Persistence::ClassMethods#create!: object = new(attributes, &block)",
        "ActiveRecord::Persistence#update: assign_attributes(attributes)",
        "ActiveRecord::Persistence#update!: assign_attributes(attributes)"
      ],
      "lib/active_record/transactions.rb" => [
        "ActiveRecord::Transactions#with_transaction_returning_status: status = yield"
      ],
      "lib/active_record/inheritance.rb" => [
        "ActiveRecord::Inheritance::ClassMethods#new: subclass.new(attributes, &block)"
      ],
      "lib/active_record/core.rb" => [
        "ActiveRecord::Core#initialize: yield self if block_given?"
      ]
    stands_on "activemodel",
      "lib/active_model/api.rb" => [
        "ActiveModel::API#initialize: assign_attributes(attributes) if attributes"
      ],
      "lib/active_model/attribute_assignment.rb" => [
        "ActiveModel::AttributeAssignment#assign_attributes: _assign_attributes(sanitize_for_mass_assignment(new_attributes))",
        "ActiveModel::AttributeAssignment#_assign_attribute: public_send(setter, v)"
      ],
      "lib/active_model/forbidden_attributes_protection.rb" => [
        "ActiveModel::ForbiddenAttributesProtection#sanitize_for_mass_assignment: raise ActiveModel::ForbiddenAttributesError if !attributes.permitted?"
      ]
    at_run_time "reflection.klass", assumed: "the class of a belongs_to is the one the facts name for it"
    # It hands values of several classes to each of the calls, on records
    # of its own in memory.
    observed_by "association_writers_conformance"
    assumes "no module that a gem puts in front of Active Record's changes how new, create, create!, assign_attributes, update, or update! hands a value to the writer of a belongs_to, or what the writer raises for",
      "no object that a library gives answers is_a? for the class of a belongs_to without being of it, as the stand-in of a test library does: where the app's own code may define an is_a?, or an object with none of Ruby's methods, the gem says no class"

    BY = [RAISES,
          "ActiveRecord::Associations::Builder::Association.define_accessors",
          "ActiveRecord::Associations::Builder::Association.define_writers",
          "ActiveRecord::Associations::SingularAssociation#writer",
          "ActiveRecord::Associations::BelongsToAssociation#replace",
          "ActiveRecord::AttributeAssignment#_assign_attributes",
          "ActiveRecord::Persistence::ClassMethods#create",
          "ActiveRecord::Persistence::ClassMethods#create!",
          "ActiveRecord::Persistence#update",
          "ActiveRecord::Persistence#update!",
          "ActiveRecord::Transactions#with_transaction_returning_status",
          "ActiveRecord::Inheritance::ClassMethods#new",
          "ActiveRecord::Core#initialize",
          "ActiveModel::API#initialize",
          "ActiveModel::AttributeAssignment#assign_attributes",
          "ActiveModel::AttributeAssignment#_assign_attribute",
          "ActiveModel::ForbiddenAttributesProtection#sanitize_for_mass_assignment"].freeze
    raises RAISES, by: BY

    # The calls that hand a value to the writer, and the values, each with
    # whether the call comes back. false is not among them: the writer lets
    # it through in Rails 8.1, and a later Rails raises something else for
    # it. The type takes false, so it holds in both.
    CALLS = %w[writer new create create! assign_attributes update update!].freeze
    VALUES = {
      "target" => true, # an object of the class
      "below" => true, # an object of a class below it
      "empty" => true, # nil
      "other" => false, # a record of another class
      "yes" => false, # true
      "key" => false, # the key of a row
      "hash" => false, # which Active Record assigns after the other attributes
      "wrapped" => false # an object that hands every call on to a target
    }.freeze
    SEEN = CALLS.flat_map { |call| VALUES.map { |value, back| ["#{call} #{value}", back] } }.to_h.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # AssociationWriters.lean holds what the conformance saw to the model:
    # a call came back exactly where the writer takes the value.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = CALLS.flat_map do |call|
        VALUES.keys.map { |value| "(#{lean.tag(value)}, #{seen.fetch("#{call} #{value}") == true})" }
      end
      lean.decide "agrees", lean.list(rows),
        about: "Each call that hands a value to the writer of a belongs_to came back only for an object of the class, nil, and false."
    end
  end
end
