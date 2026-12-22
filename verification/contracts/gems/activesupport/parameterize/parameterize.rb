# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class Parameterize < Contract
    about "String#parameterize returns the string transformed by the standard inflector."
    after "core_ext"
    stands_on "activesupport",
      "lib/active_support/core_ext/string/inflections.rb" => [
        'def parameterize(separator: "-", preserve_case: false, locale: nil)',
        "ActiveSupport::Inflector.parameterize(self, separator: separator, preserve_case: preserve_case, locale: locale)"
      ],
      "lib/active_support/inflector/transliterate.rb" => [
        "ActiveSupport::Inflector#parameterize: parameterized_string = transliterate(string, locale: locale)",
        "ActiveSupport::Inflector#transliterate: return string.dup if string.ascii_only?"
      ]
    at_run_time "String duplication and I18n transliteration", assumed: "String#dup and I18n.transliterate preserve strings, and the standard inflector handles both calls."
    assumes "No unchecked replacement of duplication or the inflector and its I18n backend."
    observed_by "parameterize_conformance", on: :archives

    gives "String#parameterize", "(?separator: untyped, ?preserve_case: untyped, ?locale: untyped) ?{ (untyped) -> untyped } -> ::String",
      by: %w[String#parameterize ActiveSupport::Inflector#parameterize ActiveSupport::Inflector#transliterate], closed: true

    def self.write(page)
      page.observed(ascii: true, unicode: true, keywords: true)
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      lean.decide "agrees", *%w[ascii unicode keywords].map { (seen.fetch(_1) == true).to_s },
        about: "ASCII, accented and keyword calls returned Strings."
    end
  end
end
