# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require_relative "plan_reader"
require_relative "plan_builder"
require_relative "line_plan_builder"

module Sigfactory
  # Compare without editing the decisions. Evidence here is conditional on
  # the translation and the reach tables shared with the Lean oracle.
  module CoreObservations
    Row = Data.define(
      :rule, #: String
      :owner, #: String
      :name, #: String
      :existing, #: String?
      :derived, #: String?
      :reason, #: String
      :hypotheses, #: Array[String]
      :sites, #: Array[String]
      :evidence #: Array[String]
    )

    #: (Array[Results::Variable], Array[Results::Decision], Hash[String, String], ?hypotheses: Array[String], ?rails_generated: Array[String], ?sites: Hash[String, [String, String]], ?line_premises: bool) -> Array[Row]
    def self.collect(variables, methods, texts, hypotheses: [], rails_generated: [], sites: {}, line_premises: false)
      targets = { "ivar" => typed(variables), "result" => typed(methods) }
      return [] if targets.values.all?(&:empty?)

      translator = Semantics::Translator.new(hypotheses:, rails_generated:, site_types: sites)
      program = translator.translate_files(texts.keys.sort.map { texts.fetch(_1) })
      builder = line_premises ? Semantics::LinePlanBuilder.new(texts) : Semantics::PlanBuilder.new
      targets.flat_map do |rule, items|
        next [] if items.empty?

        plan = if rule == "ivar"
                 builder.build_plan(program, hypotheses:)
               else
                 builder.build_result_plan(program, hypotheses:, translator:)
               end
        compare(rule, items, plan)
      end
    rescue StandardError, SystemStackError => error
      raise unless targets
      targets.flat_map do |rule, items|
        items.map { |item| Row.new(rule, item.owner, item.name, item.type, nil, error.class.to_s, [], [], []) }
      end
    end

    def self.typed(items)
      items.select { |item| item.type && item.type != "untyped" }
    end

    # Compare only non-generic absolute names and the two primitive
    # spellings. A relative name can mean different things in two scopes.
    #: (untyped) -> Array[String]?
    def self.arms(type)
      case type
      when RBS::Types::Union
        list = [] #: Array[String]
        type.types.each do |part|
          values = arms(part)
          return nil unless values

          list.concat(values)
        end
        list
      when RBS::Types::Optional
        values = arms(type.type)
        values && values + ["nil"]
      when RBS::Types::Bases::Nil, RBS::Types::Bases::Bool
        [type.to_s]
      when RBS::Types::ClassInstance
        [type.to_s] if type.args.empty? && type.name.absolute?
      end
    end

    #: (String, String) -> bool
    def self.same_arms?(left, right)
      a = arms(RBS::Parser.parse_type(left, require_eof: true))
      b = arms(RBS::Parser.parse_type(right, require_eof: true))
      return false unless a && b

      PlanReader.same_arms?(a, b)
    rescue RBS::ParsingError, SystemStackError
      false
    end

    def self.compare(rule, items, plan)
      hypotheses = sites = [] #: Array[String]
      havoc = false
      answers = PlanReader.run(plan) do |used, given, unknown|
        hypotheses = used
        sites = given
        havoc = unknown
      end
      by_key = {} #: Hash[[String, String], String?]
      canonical = {} #: Hash[[String, String], String]
      key = rule == "ivar" ? "ivar" : "method"
      plan.fetch("queries").zip(answers).each do |query, answer|
        id = query.fetch_values("klass", key)
        canonical[id] = query.fetch("canon") if answer
        by_key[id] = by_key.key?(id) ? nil : answer
      end
      items.map do |item|
        id = [item.owner.delete_prefix("::"), item.name]
        singleton = rule == "result" && item.singleton
        derived = by_key[id] unless singleton
        reason = if singleton
                   "singleton"
                 elsif !by_key.key?(id)
                   "no query"
                 elsif derived.nil?
                   havoc ? "havoc" : "refused"
                 elsif !RBS::Parser.parse_type(derived, require_eof: true)
                   "invalid RBS"
                 elsif derived == item.type
                   "same"
                 else
                   "different spelling or type"
                 end
        # These are necessary guards of the successful generated rule.
        # Reach is the supplied table, not a minimal dependency set.
        evidence = [] #: Array[String]
        if derived && ["same", "different spelling or type"].include?(reason)
          owner = canonical.fetch(id)
          reach = plan.fetch("reach").fetch(owner) { [owner] }
          evidence << (rule == "ivar" ? "deriveIvar" : "deriveResult")
          if item.type && item.type != derived && same_arms?(item.type, derived)
            evidence << "same union members"
          end
          evidence << "closed reach for #{owner}: #{reach.join(", ")}"
          if rule == "ivar"
            evidence << "initial nil and all reachable writes"
          else
            evidence << "one reachable definition on #{owner}"
            evidence << "no method alias targeting this reach"
          end
        end
        Row.new(rule, item.owner, item.name, item.type, derived, reason, hypotheses, sites, evidence)
      end
    end
  end
end
