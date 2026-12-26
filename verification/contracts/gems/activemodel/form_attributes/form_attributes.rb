# frozen_string_literal: true

# The contract of an attribute that a class with no table declares with
# ActiveModel::Attributes: what its reader gives is the type's cast of what
# was written, or nil. README.md beside this file says what it stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature: the gem types the reader and the writer of each form class of
# the booted app (Forms, FormWrites). It loads no gem of the application;
# form_attributes_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class FormAttributes < Contract
    about "An attribute of ActiveModel::Attributes in a class with no table: the reader gives nil or a value of the class that " \
      "the attribute's type casts to, whatever the object was given and however often its changes were applied."

    stands_on "activemodel",
      "lib/active_model/attributes.rb" => [
        "ActiveModel::Attributes#initialize: @attributes = self.class._default_attributes.deep_dup",
        "ActiveModel::Attributes#initialize_dup: @attributes = @attributes.deep_dup",
        "ActiveModel::Attributes#freeze: @attributes = @attributes.clone.freeze unless frozen?",
        "ActiveModel::Attributes#_write_attribute: @attributes.write_from_user(attr_name, value)",
        "ActiveModel::Attributes#attribute: @attributes.fetch_value(attr_name)"
      ],
      "lib/active_model/attribute_set.rb" => [
        "ActiveModel::AttributeSet#[]: @attributes[name] || default_attribute(name)",
        "ActiveModel::AttributeSet#fetch_value: self[name].value(&block)",
        "ActiveModel::AttributeSet#write_from_user: @attributes[name] = self[name].with_value_from_user(value)",
        "ActiveModel::AttributeSet#write_from_database: @attributes[name] = self[name].with_value_from_database(value)",
        "ActiveModel::AttributeSet#deep_dup: AttributeSet.new(attributes.transform_values(&:dup_or_share))",
        "ActiveModel::AttributeSet#map: new_attributes = attributes.transform_values(&block)"
      ],
      "lib/active_model/attribute.rb" => [
        "ActiveModel::Attribute#initialize: @value = value unless value.nil?",
        "ActiveModel::Attribute#value: @value = type_cast(value_before_type_cast) unless defined?(@value)",
        "ActiveModel::Attribute#with_value_from_user: self.class.from_user(name, value, type, original_attribute || self)",
        "ActiveModel::Attribute#with_value_from_database: self.class.from_database(name, value, type)",
        "ActiveModel::Attribute#forgetting_assignment: with_value_from_database(value_for_database)",
        "ActiveModel::Attribute#value_for_database: @value_for_database = _value_for_database",
        "ActiveModel::Attribute#_value_for_database: type.serialize(value)",
        "ActiveModel::Attribute#dup_or_share: dup",
        "ActiveModel::Attribute#initialize_dup: @value = @value.dup",
        "ActiveModel::Attribute::FromUser#type_cast: type.cast(value)",
        "ActiveModel::Attribute::FromUser#_value_for_database: Type::SerializeCastValue.serialize(type, value)",
        "ActiveModel::Attribute::FromDatabase#type_cast: type.deserialize(value)",
        "ActiveModel::Attribute::FromDatabase#forgetting_assignment: with_value_from_database(value_before_type_cast)",
        "ActiveModel::Attribute::WithCastValue#type_cast: value"
      ],
      "lib/active_model/attribute/user_provided_default.rb" => [
        "ActiveModel::Attribute::UserProvidedDefault#value_before_type_cast: @memoized_value_before_type_cast ||= user_provided_value.call",
        "ActiveModel::Attribute::UserProvidedDefault#dup_or_share: if @user_provided_value.is_a?(Proc)"
      ],
      "lib/active_model/type/serialize_cast_value.rb" => [
        "ActiveModel::Type::SerializeCastValue.serialize: type.serialize_cast_value(value)"
      ],
      "lib/active_model/type/value.rb" => [
        "ActiveModel::Type::Value#cast: cast_value(value) unless value.nil?",
        "ActiveModel::Type::Value#deserialize: cast(value)",
        "ActiveModel::Type::Value#serialize: value"
      ],
      "lib/active_model/type/helpers/numeric.rb" => [
        "ActiveModel::Type::Helpers::Numeric#cast: super(value)",
        "ActiveModel::Type::Helpers::Numeric#serialize: cast(value)",
        "ActiveModel::Type::Helpers::Numeric#serialize_cast_value: value"
      ],
      "lib/active_model/type/integer.rb" => [
        "ActiveModel::Type::Integer#cast_value: value.to_i rescue nil",
        "ActiveModel::Type::Integer#deserialize: value.to_i",
        "ActiveModel::Type::Integer#serialize: int = value.to_i",
        "ActiveModel::Type::Integer#serialize_cast_value: value"
      ],
      "lib/active_model/type/big_integer.rb" => [
        "ActiveModel::Type::BigInteger#serialize: int = value.to_i",
        "ActiveModel::Type::BigInteger#serialize_cast_value: value"
      ],
      "lib/active_model/type/float.rb" => ["ActiveModel::Type::Float#cast_value: else value.to_f"],
      "lib/active_model/type/decimal.rb" => [
        "ActiveModel::Type::Decimal#cast_value: apply_scale(casted_value)",
        "ActiveModel::Type::Decimal#convert_float_to_big_decimal: BigDecimal(apply_scale(value), float_precision)",
        "ActiveModel::Type::Decimal#apply_scale: value.round(scale)"
      ],
      "lib/active_model/type/boolean.rb" => [
        "ActiveModel::Type::Boolean#cast_value: !FALSE_VALUES.include?(value)",
        "ActiveModel::Type::Boolean#serialize: cast(value)",
        "ActiveModel::Type::Boolean#serialize_cast_value: value"
      ],
      "lib/active_model/type/immutable_string.rb" => [
        "ActiveModel::Type::ImmutableString#initialize: @true  = -(args.delete(:true)&.to_s  || \"t\")",
        "ActiveModel::Type::ImmutableString#cast_value: else value.to_s.freeze",
        "ActiveModel::Type::ImmutableString#serialize: when ::Numeric, ::Symbol, ActiveSupport::Duration then value.to_s",
        "ActiveModel::Type::ImmutableString#serialize_cast_value: value"
      ],
      "lib/active_model/type/string.rb" => ["ActiveModel::Type::String#cast_value: when ::String then ::String.new(value)"]
    at_run_time "the value that was written", assumed: "it converts as Ruby's own classes do"
    at_run_time "the type object of the attribute", guarded: "the gem types an attribute only where the booted app holds a type object of exactly one of Active Model's own classes, with no method of its own"
    at_run_time "ActiveModel::Type::Boolean::FALSE_VALUES", free: "either answer of include? is true or false"
    at_run_time "self.class._default_attributes", guarded: "the gem asks the booted app what each class holds there, and leaves the attribute untyped where code run after the boot may change it"
    observed_by "form_attributes_conformance", on: :archives
    assumes "whatever reaches new, assign_attributes, attributes=, or a writer of a form class converts as Ruby's own classes do: " \
      "its to_i gives an Integer, its to_f a Float, its to_d a BigDecimal, and its to_s a String"

    READER = "ActiveModel::Attributes#attribute"
    BY = premises.fetch("activemodel").values.flatten.map { _1.split(": ", 2).first }.uniq.freeze
    forwards READER, by: BY

    # What the conformance must see: for each type, the classes its reader
    # gave over every value written, one after the other, and applied.
    READS = {
      "integer" => %w[Integer NilClass], "big_integer" => %w[Integer NilClass], "float" => %w[Float NilClass],
      "decimal" => %w[BigDecimal NilClass], "decimal, scale: 0" => %w[Integer NilClass],
      "boolean" => %w[FalseClass NilClass TrueClass], "string" => %w[NilClass String], "immutable_string" => %w[NilClass String]
    }.freeze
    SEEN = { "reads" => READS }.freeze
    KINDS = { "integer" => :integer, "big_integer" => :integer, "float" => :float, "decimal" => :decimal, "decimal, scale: 0" => :whole_decimal,
              "boolean" => :boolean, "string" => :string, "immutable_string" => :string }.freeze
    CLASSES = { "NilClass" => :nothing, "Integer" => :integer, "Float" => :float, "BigDecimal" => :big_decimal,
                "TrueClass" => :truth, "FalseClass" => :truth, "String" => :string }.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # FormAttributes.lean holds each class that a reader gave to the ones
    # the model gives for the type.
    def self.certify(lean, report, _signatures)
      reads = report.fetch("observations").fetch("reads")
      rows = KINDS.map { |name, kind| lean.tuple(lean.tag(kind), lean.tags(reads.fetch(name).map { CLASSES.fetch(_1) })) }
      lean.decide "agrees", lean.list(rows), about: "Each reader gave nil or its type's class."
    end
  end
end
