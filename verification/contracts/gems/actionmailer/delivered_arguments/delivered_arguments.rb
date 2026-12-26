# frozen_string_literal: true

# Prove that deliver_later hands a mailer's action the arguments of the
# class call as Active Job gives them back: the delivery job calls the
# class method again with them, and Active Job gives back nil, true,
# false, an Integer, a Float, and a Symbol as they were, a String as a
# String, and a record as the record of its class that the default
# Global ID locator finds. The types of an action's parameters stand on
# it (lib/sigfactory/performed.rb). This contract reads no app code.
require_relative "../../../contract"

module Contracts
  class DeliveredArguments < Contract
    about "deliver_later hands a mailer's action the arguments of the class call, with nil, true, false, Integer, Float, Symbol, String, and records of a model's class given back as that class."
    after "mailer_actions"
    stands_on "actionmailer",
      "lib/action_mailer/message_delivery.rb" => [
        "ActionMailer::MessageDelivery#enqueue_delivery: @mailer_class.name, @action.to_s, delivery_method.to_s, args: @args)"
      ],
      "lib/action_mailer/mail_delivery_job.rb" => [
        "ActionMailer::MailDeliveryJob#perform: mailer_class = params ? mailer.constantize.with(params) : mailer.constantize",
        "ActionMailer::MailDeliveryJob#perform: mailer_class.public_send(mail_method, *args)"
      ]
    stands_on "activejob",
      "lib/active_job/arguments.rb" => [
        "ActiveJob::Arguments#serialize_argument: when nil, true, false, Integer, Float # Types that can hardly be subclassed",
        "ActiveJob::Arguments#serialize_argument: if argument.class == String",
        "ActiveJob::Arguments#serialize_argument: convert_to_global_id_hash(argument)",
        "ActiveJob::Arguments#deserialize_argument: when nil, true, false, String, Integer, Float",
        "ActiveJob::Arguments#deserialize_argument: deserialize_global_id argument",
        "ActiveJob::Arguments#deserialize_global_id: GlobalID::Locator.locate hash[GLOBALID_KEY]",
        "ActiveJob::Arguments#convert_to_global_id_hash: { GLOBALID_KEY => argument.to_global_id.to_s }"
      ],
      "lib/active_job/serializers/symbol_serializer.rb" => [
        "ActiveJob::Serializers::SymbolSerializer#deserialize: argument[\"value\"].to_sym"
      ]
    stands_on "globalid", "lib/global_id/locator.rb" => [
      "GlobalID::Locator::<<self#locate: locator = locator_for(gid)",
      ["GlobalID::Locator::<<self#locator_for: @locators.fetch(normalize_app(gid.app)) { default_locator }", "GlobalID::Locator::<<self#locator_for: @locators.fetch(normalize_app(gid.app)) { DEFAULT_LOCATOR }"],
      "GlobalID::Locator::BaseLocator#locate: model_class.find gid.model_id"
    ]
    at_run_time "each mailer's delivery job, the Global ID locators, and the Active Job serializers",
      free: "Reflect reads them from the booted app for each mailer (delivered_later), and an action keeps a type only where they are Rails' own"
    observed_by "delivered_arguments_conformance"
    assumes "A model's find, where the app does not define it, gives a record of the model's class",
      "The record's primary key has the shape it had when deliver_later was called"
    BY = %w[
      ActionMailer::MailDeliveryJob#perform
      ActionMailer::MessageDelivery#enqueue_delivery
      ActiveJob::Arguments#serialize_argument
      ActiveJob::Arguments#deserialize_argument
      ActiveJob::Arguments#deserialize_global_id
      ActiveJob::Arguments#convert_to_global_id_hash
      ActiveJob::Serializers::SymbolSerializer#deserialize
      GlobalID::Locator::<<self#locate
      GlobalID::Locator::<<self#locator_for
      GlobalID::Locator::BaseLocator#locate
    ].freeze
    forwards BY.first, by: BY

    # The classes the conformance saw come back, by the class it passed.
    SEEN = {
      "NilClass" => "NilClass", "TrueClass" => "TrueClass", "FalseClass" => "FalseClass", "Integer" => "Integer", "Float" => "Float",
      "Symbol" => "Symbol", "String" => "String", "ActiveSupport::SafeBuffer" => "String", "record" => "record"
    }.freeze

    # Lean holds what the conformance saw to the model: each class came
    # back as the class the model gives it.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("classes")
      lean.decide "agrees", lean.tag(seen == SEEN ? "as_modelled" : "other"),
        about: "Each argument the delivery job handed the action came back as the class the model gives it."
    end

    def self.write(page)
      page.observed(classes: SEEN)
    end
  end
end
