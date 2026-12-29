# frozen_string_literal: true

# The contract of the methods that has_one writes to make a record:
# build_profile, create_profile, and create_profile! take attributes of the
# target model alone, whatever columns the owner has, and give a record of
# the target. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type. It
# loads no gem; has_one_builders_conformance.rb calls the methods.

require_relative "../../../contract"

module Contracts
  class HasOneBuilders < Contract
    about "build_x, create_x, and create_x! of a has_one take attributes of the target model and give a record of it; create_x and create_x! raise on an owner that is not saved, and create_x! on a record that is not valid. It holds where the owner has no such record yet, or one that can be let go: else all three raise."
    after "singular_associations"

    stands_on "activerecord",
      "lib/active_record/associations/builder/singular_association.rb" => [
        "ActiveRecord::Associations::Builder::SingularAssociation.define_constructors: mixin.class_eval <<-CODE, __FILE__, __LINE__ + 1"
      ],
      "lib/active_record/associations/singular_association.rb" => [
        "ActiveRecord::Associations::SingularAssociation#build: record = build_record(attributes, &block)",
        "ActiveRecord::Associations::SingularAssociation#build: record",
        "ActiveRecord::Associations::SingularAssociation#_create_record: saved = record.save",
        "ActiveRecord::Associations::SingularAssociation#_create_record: raise RecordInvalid.new(record) if !saved && raise_error",
        "ActiveRecord::Associations::SingularAssociation#_create_record: record"
      ],
      "lib/active_record/associations/has_one_association.rb" => [
        "ActiveRecord::Associations::HasOneAssociation#_create_record: raise ActiveRecord::RecordNotSaved.new(\"You cannot call create unless the parent is saved\", owner)",
        "ActiveRecord::Associations::HasOneAssociation#_create_record: super"
      ],
      "lib/active_record/associations/association.rb" => [
        "ActiveRecord::Associations::Association#create: _create_record(attributes, &block)",
        "ActiveRecord::Associations::Association#create!: _create_record(attributes, true, &block)",
        "ActiveRecord::Associations::Association#build_record: reflection.build_association(attributes) do |record|"
      ],
      "lib/active_record/reflection.rb" => [
        "ActiveRecord::Reflection::AbstractReflection#build_association: klass.new(attributes, &block)"
      ]
    at_run_time "whether the owner is saved", free: "the model takes it as a part of the call"
    at_run_time "whether the record is valid", free: "the model takes it as a part of the call: create gives the record unsaved, and create! raises"
    at_run_time "the record that the owner has in the association already", guarded: "the model speaks of an owner with none, or with one that can be let go; the conformance holds that the calls raise where it cannot"
    observed_by "has_one_builders_conformance"

    METHODS = %w[build create create!].freeze
    # Where a column of the name that the call is given stands, or that its
    # value fails a validation of the target.
    GIVEN = { "target" => [true, false, true], "owner" => [false, true, true], "both" => [true, true, true], "neither" => [false, false, true],
              "invalid" => [true, false, false] }.freeze

    # What each call gave: a record of the target, saved or not, or the
    # error it raised.
    SEEN = {
      results: {
        "build" => { "saved target" => "built", "saved owner" => "unknown", "saved both" => "built", "saved neither" => "unknown", "saved invalid" => "built",
                     "new target" => "built", "new owner" => "unknown", "new both" => "built", "new neither" => "unknown", "new invalid" => "built" },
        "create" => { "saved target" => "saved", "saved owner" => "unknown", "saved both" => "saved", "saved neither" => "unknown", "saved invalid" => "built",
                      "new target" => "notSaved", "new owner" => "notSaved", "new both" => "notSaved", "new neither" => "notSaved", "new invalid" => "notSaved" },
        "create!" => { "saved target" => "saved", "saved owner" => "unknown", "saved both" => "saved", "saved neither" => "unknown", "saved invalid" => "invalid",
                       "new target" => "notSaved", "new owner" => "notSaved", "new both" => "notSaved", "new neither" => "notSaved", "new invalid" => "notSaved" }
      }
    }.freeze
    GIVES = %w[built saved unknown notSaved invalid].freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      report.fetch("observations").fetch("results").each do |method, rows|
        seen = SEEN[:results].fetch(method).keys.map do |row|
          owner, given = row.split
          given = GIVEN.fetch(given)
          call = "{ method := .#{method == "create!" ? "createBang" : method}, ownerSaved := #{owner == "saved"}, onTarget := #{given[0]}, onOwner := #{given[1]}, valid := #{given[2]} }"
          lean.tuple(call, lean.tag(GIVES.include?(rows.fetch(row)) ? rows.fetch(row) : "other"))
        end
        lean.decide "agrees", lean.list(seen), about: "#{method} took the target's attributes alone and gave what its body ends with."
      end
    end

    def self.examples(_probe, _report) = nil
  end
end
