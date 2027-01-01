# frozen_string_literal: true

require_relative "../../../contract"

module Contracts
  class ArrayIndex < Contract
    about "For an Array, index_by stores each yielded element under the key returned by the block."
    after "core_ext"
    stands_on "activesupport", "lib/active_support/core_ext/enumerable.rb" => [
      "Enumerable#index_by: if block_given?",
      "Enumerable#index_by: each { |elem| result[yield(elem)] = elem }",
      "Enumerable#index_by: to_enum(:index_by) { size if respond_to?(:size) }"
    ]
    at_run_time "Array iteration and block detection", guarded: "the booted app and checked sources are checked for replacements of each and block_given?"
    observed_by "array_index_conformance"
    assumes "Ruby's Hash stores the element supplied to []= and the block's normal result is its key"
    # Try the no-block overload first. A block passed as &value with an
    # unknown type might be nil, in which case the method returns an enumerator.
    TYPE = "() -> untyped | [K] () { (E) -> K } -> ::Hash[K, E]"
    gives "Array#index_by", TYPE, by: "Enumerable#index_by", answered_by: "Enumerable", expands: "array_indexes",
      core: %w[Array#each Array#block_given?], closed: true

    SEEN = ["empty", "last", "first", "Enumerator"].freeze
    def self.write(page)
      page.observed(results: SEEN)
      page.add("class ::Array[unchecked out E]\n  def index_by: #{TYPE}\nend\n")
    end

    def self.certify(lean, report, signatures)
      seen = report.fetch("observations").fetch("results")
      written = signatures.overloads("Array", "index_by")
      lean.decide "agrees", lean.list(seen.map { lean.string(_1) }), lean.list(written.map { lean.string(_1) }),
        about: "the last element for each key survives and the no-block call stays open."
    end

    def self.examples(probe, _report)
      list = "::Array[::Integer]"
      probe.accepts "list.index_by { |n| n.to_s }", list:, as: "::Hash[::String, ::Integer]"
      probe.accepts "list.index_by(&:to_s)", list:, as: "::Hash[::String, ::Integer]"
      probe.accepts "list.index_by", list:, as: "::Enumerator[::Integer, untyped]"
      probe.refuses "list.index_by { |n| n }", list:, as: "::Hash[::String, ::Integer]"
      probe.refuses "list.index_by { |n| n.to_s }.values.first&.upcase", list:, as: "untyped", because: "Ruby::NoMethod"
    end
  end
end
