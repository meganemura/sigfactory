# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("parameterize", on: :archives, dependencies_of: %w[activesupport]) do |check|
  require "active_support"
  require "active_support/core_ext/string/inflections"

  check.observing do
    check.saw(ascii: "A B".parameterize == "a-b", unicode: "Café".parameterize == "cafe",
              keywords: "A B".parameterize(separator: "_", preserve_case: true, locale: :en) == "A_B")
  end
end
