# frozen_string_literal: true

# The contract of an argument of a GraphQL resolver or input object: the
# keyword of `resolve`, and the reader of an input object, get what the cast
# of the declared type gives. README.md beside this file says what it
# stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature: the gem types the keywords and the readers of the booted app
# (GraphqlArguments, GraphqlUses). It loads no gem of the application;
# graphql_arguments_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class GraphqlArguments < Contract
    about "An argument of a GraphQL resolver or input object: the keyword of resolve, or the reader, gets a value of the class that the declared " \
      "type casts to, nil only where the argument may be null, and a declared default through the same cast."

    stands_on "graphql",
      "lib/graphql/execution/interpreter/runtime.rb" => [
        "GraphQL::Execution::Interpreter::Runtime#evaluate_selection: @query.arguments_cache.dataload_for(ast_node, field_defn, owner_object) do |resolved_arguments|",
        "GraphQL::Execution::Interpreter::Runtime#evaluate_selection_with_args: resolved_arguments = resolved_arguments.merge_extras(extra_args)",
        "GraphQL::Execution::Interpreter::Runtime#evaluate_selection_with_resolved_keyword_args: field_defn.resolve(object, kwarg_arguments, context)"
      ],
      "lib/graphql/execution/interpreter/arguments_cache.rb" => [
        "GraphQL::Execution::Interpreter::ArgumentsCache#dataload_for: argument_owner.coerce_arguments(parent_object, args_hash, @query.context) do |resolved_args|",
        "GraphQL::Execution::Interpreter::ArgumentsCache.prepare_args_hash: v = prepare_args_hash(query, arg.value)"
      ],
      "lib/graphql/execution/interpreter/arguments.rb" => [
        "GraphQL::Execution::Interpreter::Arguments#initialize: @keyword_arguments[name] = arg_val.value",
        "GraphQL::Execution::Interpreter::Arguments#merge_extras: keyword_arguments: keyword_arguments.merge(extra_args)"
      ],
      "lib/graphql/schema/member/has_arguments.rb" => [
        "GraphQL::Schema::Member::HasArguments#coerce_arguments: arg_defn.coerce_into_values(parent_object, values, context, argument_values)"
      ],
      "lib/graphql/schema/argument.rb" => [
        "GraphQL::Schema::Argument#coerce_into_values: type.coerce_input(value, context)",
        "GraphQL::Schema::Argument#prepare_value: value = recursively_prepare_input_object(value, type, context)",
        "GraphQL::Schema::Argument#recursively_prepare_input_object: value.prepare",
        "GraphQL::Schema::Argument#handle_or_reraise_arg_error: handled_err = context.schema.handle_or_reraise(context, err)",
        "GraphQL::Schema::Argument#load_and_authorize_value: if load_method_owner.respond_to?(arg_load_method)"
      ],
      "lib/graphql/schema/non_null.rb" => [
        "GraphQL::Schema::NonNull#coerce_input: of_type.coerce_input(value, ctx)",
        "GraphQL::Schema::NonNull#validate_input: result.add_problem(\"Expected value to not be null\")"
      ],
      "lib/graphql/schema/member/validates_input.rb" => [
        "GraphQL::Schema::Member::ValidatesInput#validate_input: validate_non_null_input(val, ctx, max_errors: max_errors) || Query::InputValidationResult::VALID",
        "GraphQL::Schema::Member::ValidatesInput#coerce_isolated_input: coerce_input(v, GraphQL::Query::NullContext.instance)"
      ],
      "lib/graphql/schema/scalar.rb" => ["GraphQL::Schema::Scalar::<<self#validate_non_null_input: coerce_input(value, ctx)"],
      "lib/graphql/types/int.rb" => ["GraphQL::Types::Int.coerce_input: return if !value.is_a?(Integer)"],
      "lib/graphql/types/float.rb" => ["GraphQL::Types::Float.coerce_input: value = value.to_f"],
      "lib/graphql/types/string.rb" => ["GraphQL::Types::String.coerce_input: value.is_a?(::String) ? value : nil"],
      "lib/graphql/types/id.rb" => ["GraphQL::Types::ID.coerce_input: value.to_s"],
      "lib/graphql/types/boolean.rb" => ["GraphQL::Types::Boolean.coerce_input: (value == true || value == false) ? value : nil"],
      "lib/graphql/types/iso_8601_date.rb" => ["GraphQL::Types::ISO8601Date.coerce_input: Date.iso8601(value)"],
      "lib/graphql/types/iso_8601_date_time.rb" => ["GraphQL::Types::ISO8601DateTime.coerce_input: Time.iso8601(str_value)"],
      "lib/graphql/schema/enum.rb" => [
        "GraphQL::Schema::Enum::<<self#coerce_input: if v = (all_values.find { |val| val.graphql_name == value_name } || all_values.find { |val| val.value == value_name })",
        "GraphQL::Schema::Enum::<<self#validate_non_null_input: matching_value = allowed_values.find { |v| v.graphql_name == value_name }"
      ],
      "lib/graphql/schema/input_object.rb" => [
        "GraphQL::Schema::InputObject#initialize: @ruby_style_hash = ruby_kwargs",
        "GraphQL::Schema::InputObject#[]: @ruby_style_hash[key]",
        "GraphQL::Schema::InputObject#prepare: self",
        "GraphQL::Schema::InputObject#to_kwargs: @ruby_style_hash.dup",
        "GraphQL::Schema::InputObject#validate_for: Schema::Validator.validate!(self.class.validators, object, context, @ruby_style_hash, as: self.class)",
        "GraphQL::Schema::InputObject::<<self#coerce_input: self.new(resolved_arguments, ruby_kwargs: resolved_arguments.keyword_arguments, context: ctx, defaults_used: nil)",
        "GraphQL::Schema::InputObject::<<self#define_accessor_method: self[method_name]",
        "GraphQL::Schema::InputObject::<<self#validate_non_null_input: argument_result = argument.type.validate_input(value, ctx)"
      ],
      "lib/graphql/schema/field.rb" => [
        "GraphQL::Schema::Field#resolve: obj = @resolver_class.new(object: obj, context: query_ctx, field: self)",
        "GraphQL::Schema::Field#with_extensions: value = run_extensions_before_resolve(obj, args, ctx, extended) do |obj, args|",
        "GraphQL::Schema::Field#run_extensions_before_resolve: extension.resolve(object: obj, arguments: args, context: ctx) do |extended_obj, extended_args, memo|"
      ],
      "lib/graphql/schema/field_extension.rb" => ["GraphQL::Schema::FieldExtension#resolve: yield(object.nil? ? objects : object, arguments, nil)"],
      "lib/graphql/schema/field/connection_extension.rb" => ["GraphQL::Schema::Field::ConnectionExtension#resolve: yield(object || objects, next_args, original_arguments)"],
      "lib/graphql/schema/resolver.rb" => [
        "GraphQL::Schema::Resolver#initialize: @arguments_by_keyword[arg.keyword] = arg",
        "GraphQL::Schema::Resolver#resolve_with_support: call_resolve(loaded_args)",
        "GraphQL::Schema::Resolver#load_arguments: prepped_value = prepared_args[key] = arg_defn.load_and_authorize_value(self, value, context)",
        "GraphQL::Schema::Resolver#call_resolve: public_send(self.class.resolve_method, **args_hash)"
      ],
      "lib/graphql/schema/has_single_input_argument.rb" => [
        "GraphQL::Schema::HasSingleInputArgument#resolve_with_support: input_kwargs = flatten_arguments(inputs)",
        "GraphQL::Schema::HasSingleInputArgument#flatten_arguments: input_kwargs = input.to_h"
      ],
      "lib/graphql/schema/relay_classic_mutation.rb" => ["GraphQL::Schema::RelayClassicMutation#resolve_with_support: input = inputs[:input].to_kwargs"],
      "lib/graphql/query/validation_pipeline.rb" => [
        "GraphQL::Query::ValidationPipeline#ensure_has_validated: validator = @query.static_validator || @schema.static_validator"
      ],
      "lib/graphql/static_validation/validator.rb" => ["GraphQL::StaticValidation::Validator#validate: rules_to_use = validate ? @rules : []"],
      "lib/graphql/static_validation/rules/argument_literals_are_compatible.rb" => [
        "GraphQL::StaticValidation::ArgumentLiteralsAreCompatible#on_argument: validation_result = context.validate_literal(node.value, arg_defn.type)"
      ],
      "lib/graphql/static_validation/rules/required_arguments_are_present.rb" => [
        "GraphQL::StaticValidation::RequiredArgumentsArePresent#assert_required_args: missing_names = required_argument_names - present_argument_names"
      ],
      "lib/graphql/static_validation/rules/required_input_object_attributes_are_present.rb" => [
        "GraphQL::StaticValidation::RequiredInputObjectAttributesArePresent#validate_input_object: missing_fields = required_fields - present_fields"
      ],
      "lib/graphql/static_validation/rules/variable_usages_are_allowed.rb" => [
        "GraphQL::StaticValidation::VariableUsagesAreAllowed#initialize: @allow_legacy_invalid_variable_usages = schema.allow_legacy_invalid_variable_usages #: bool?",
        "GraphQL::StaticValidation::VariableUsagesAreAllowed#validate_usage: arg_defn = types.argument(argument_owner, arg_node.name)"
      ],
      "lib/graphql/execution/variable_values.rb" => [
        "GraphQL::Execution::VariableValues#build_values: coerce_variable_value(provided_value, variable_type, path, validation_result, remaining_errors)",
        "GraphQL::Execution::VariableValues#coerce_variable_value: result.add_problem(UNEXPECTED_NULL_MESSAGE, path.dup)",
        "GraphQL::Execution::VariableValues#coerce_scalar_value: type.validate_non_null_input(value, @context)",
        "GraphQL::Execution::VariableValues#coerce_input_object_value: coerced_obj[argument.keyword] = coerce_variable_value(argument_value, argument.type, path, result, nil)"
      ]
    at_run_time "the arguments that a class declares", guarded: "the gem asks the booted app for every definition of every argument, and leaves out each that code run after the boot may change"
    at_run_time "the schema's type_error, rescue_from, and unauthorized_object", guarded: "the gem types nothing where a schema of the booted app gives a value of its own for an error of a cast"
    at_run_time "schema.allow_legacy_invalid_variable_usages", guarded: "a required argument has no type where a schema of the booted app does not set it to false"
    at_run_time "query.validate and query.static_validator", guarded: "a required argument has no type where a text may turn the validation off"
    observed_by "graphql_arguments_conformance", on: :archives

    RESOLVE = "GraphQL::Schema::Resolver#call_resolve"
    BY = premises.fetch("graphql").values.flatten.map { _1.split(": ", 2).first }.uniq.freeze
    forwards RESOLVE, by: BY

    # What the conformance must see: for each type, the classes that a
    # keyword of resolve and a reader of an input object got, over every
    # literal and variable, where the argument is required and where not.
    CASTS = {
      "Int" => %w[Integer], "Float" => %w[Float], "String" => %w[String], "ID" => %w[String], "Boolean" => %w[FalseClass TrueClass],
      "ISO8601Date" => %w[Date], "ISO8601DateTime" => %w[Time], "Enum" => %w[Integer String]
    }.freeze
    SEEN = { "required" => CASTS, "optional" => CASTS.transform_values { (_1 + ["NilClass"]).sort } }.freeze
    KINDS = { "Int" => :integer, "Float" => :float, "String" => :string, "ID" => :id, "Boolean" => :boolean, "ISO8601Date" => :date, "ISO8601DateTime" => :time, "Enum" => :enum }.freeze
    CLASSES = { "NilClass" => :nothing, "Integer" => :integer, "Float" => :float, "String" => :string, "TrueClass" => :truth, "FalseClass" => :truth, "Date" => :date, "Time" => :time }.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # GraphqlArguments.lean holds each class that a method got to the ones
    # the model gives for the type.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = [["required", true], ["optional", false]].flat_map do |key, required|
        KINDS.map { |name, kind| lean.tuple(lean.tag(kind), required.to_s, lean.tags(seen.fetch(key).fetch(name).map { CLASSES.fetch(_1) }.uniq)) }
      end
      lean.decide "agrees", lean.list(rows), about: "Each method got a value of its argument's class, and nil only where the argument may be null."
    end
  end
end
