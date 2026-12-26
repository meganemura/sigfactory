# frozen_string_literal: true

# Reads full_messages on the installed Active Model: with no error, with
# errors, on a dup, and after copy! took another collection.
#
# Boundary: it makes a plain class of its own, and no application.

require_relative "../../../conformance"

module ErrorMessagesConformance
  class Parcel
    def self.model_name = ActiveModel::Name.new(self, nil, "Parcel")
  end

  # What copy! asks of the object it copies from.
  class Source
    def errors = self
    def deep_dup = self
    def each = self
    def map = 7
  end
end

Contracts::Conformance.run("error_messages", application: false, plan: :required) do |check|
  require "active_model"
  ErrorMessagesConformance::Parcel.include(ActiveModel::Validations)

  check.observing do
    errors = ErrorMessagesConformance::Parcel.new.errors
    lists = [errors.full_messages]
    errors.add(:base, "is lost")
    errors.add(:base, 7)
    lists << errors.full_messages << errors.dup.full_messages
    copied = ErrorMessagesConformance::Parcel.new.errors
    copied.copy!(ErrorMessagesConformance::Source.new)
    check.saw(lists: lists.map { _1.class.name }, messages: lists[1].map { _1.class.name }, copied: copied.full_messages.class.name)
  end
end
