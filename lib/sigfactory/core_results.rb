# frozen_string_literal: true
# rbs_inline: enabled

require_relative "core_ivar"
require_relative "results"

module Sigfactory
  # Gates method result types through an external proved Lean checker when
  # SIGFACTORY_CORE_RESULTS=1 is enabled (default off).
  #
  # Responsibility: hand the checked Ruby files to the checker under the rule
  # "result", with the same hypotheses, generated Rails names, and write-site
  # types as the instance-variable gate (a result can read an instance
  # variable), and keep only the result types the checker accepts. Fails closed
  # to untyped whenever the checker is unavailable, exits non-zero, refuses a
  # method, or disagrees with the rounds.
  #
  # The gate only withdraws, as CoreIvar does, and compares types with the same
  # member rule (`CoreIvar.same_members?`), so the two gates cannot disagree on
  # what counts as the same type.
  #
  # Boundary: does not depend on Lean at gem runtime and never ships Lean.
  module CoreResults
    # @rbs decisions: Array[Results::Decision]
    # @rbs texts: Hash[String, String]
    # @rbs hypotheses: Array[String]
    # @rbs rails_generated: Array[String]
    # @rbs site_types: Hash[String, String]
    # @rbs used_hypotheses: Hash[String, Array[String]]?
    #: (Array[Results::Decision], Hash[String, String], ?hypotheses: Array[String], ?rails_generated: Array[String], ?site_types: Hash[String, String], ?used_hypotheses: Hash[String, Array[String]]?) -> Array[Results::Decision]
    def self.gate(decisions, texts, hypotheses: CoreIvar.hypotheses, rails_generated: [], site_types: {}, used_hypotheses: nil)
      return decisions if decisions.empty?

      checker = ENV["SIGFACTORY_CORE_CHECKER"]
      if checker.nil? || checker.empty? || !File.file?(checker)
        return refuse_all(decisions, "core_results: checker unavailable (set SIGFACTORY_CORE_CHECKER)")
      end

      allow_named = hypotheses.include?("H_checker_site")
      passed_sites = allow_named ? site_types : {} #: Hash[String, String]
      accepted, row_hyps = CoreIvar.run_checker_with_provenance(
        checker,
        texts,
        hypotheses: hypotheses,
        rails_generated: rails_generated,
        site_types: passed_sites,
        rule: "result",
        item_key: "method"
      )
      return refuse_all(decisions, "core_results: checker failed") if accepted.nil?

      decisions.map do |decision|
        decided = decide(decision, accepted, allow_named: allow_named)
        if used_hypotheses && decided.type
          hyps = row_hyps[[decided.owner.delete_prefix("::"), decided.name]]
          if hyps && !hyps.empty?
            used_hypotheses["m:#{decided.owner}##{decided.name}"] = hyps.map { "hypothesis:#{_1}" }
          end
        end
        decided
      end
    end

    # @rbs decision: Results::Decision
    # @rbs accepted: Hash[[String, String], Array[String]?]
    # @rbs allow_named: bool
    #: (Results::Decision, Hash[[String, String], Array[String]?], ?allow_named: bool) -> Results::Decision
    def self.decide(decision, accepted, allow_named: false)
      product = decision.type
      # An untyped decision keeps its own reason: the checker cannot add a type.
      return decision if product.nil?

      # The Lean rule reads instance methods only.
      if decision.singleton
        return decision.with(type: nil, reason: "core_results: singleton methods not proved", pure: false)
      end

      types = accepted[[decision.owner.delete_prefix("::"), decision.name]]
      if types.nil? || types.empty?
        return decision.with(type: nil, reason: "core_results: refused by Lean checker", pure: false)
      end

      rbs = CoreIvar.map_types(types, allow_named: allow_named)
      return decision.with(type: nil, reason: "core_results: unmapped type from Lean checker", pure: false) if rbs.nil?
      return decision if CoreIvar.same_members?(rbs, product)

      decision.with(type: nil, reason: "core_results: Lean type #{rbs} differs from rounds #{product}", pure: false)
    end

    # @rbs decisions: Array[Results::Decision]
    # @rbs reason: String
    #: (Array[Results::Decision], String) -> Array[Results::Decision]
    def self.refuse_all(decisions, reason)
      decisions.map { _1.type.nil? ? _1 : _1.with(type: nil, reason: reason, pure: false) }
    end
  end
end
