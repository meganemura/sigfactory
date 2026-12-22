# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("error_messages", on: :archives, dependencies_of: %w[activemodel]) do |check|
  require "active_model"

  check.observing do
    errors = ActiveModel::Errors.new(Object.new)
    empty = errors.full_messages == []
    errors.objects << Struct.new(:full_message).new("one")
    duplicate = errors.dup.full_messages == ["one"]
    errors.objects << Struct.new(:full_message).new(7)
    check.saw(empty: empty, duplicate: duplicate, heterogeneous: errors.full_messages == ["one", 7])
  end
end
