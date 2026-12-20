# frozen_string_literal: true

# An inference-only measurement on settled files. The base Writer's
# contract denominators and the Shop report are deliberately unchanged.
require_relative "../lean/selection"
require_relative "verified_methods"
require_relative "../targets/case_returns"
require "digest"

module ConstructorMethod
  KEY = "GitBranchnameGenerator#initialize"
  THEOREM = "Sigfactory.ConstructorMethod.verified"
  module_function

  def inventory(app)
    paths = Dir.glob("sig/sigfactory/**/*.rbs", File::FNM_DOTMATCH, base: app).sort
    files = paths.to_h { |path| [path, File.read(File.join(app, path))] }
    where = {}
    all = VerifiedGeneration.definitions(files, nil, where)
    [all, where, Digest::SHA256.hexdigest(files.to_json)]
  end

  def evidence(trace, rows, definitions, signature)
    rounds = trace.fetch("rounds")
    raise "did not converge" unless rounds.fetch("equal") == true
    raise "unstable parameters" unless rounds.fetch("parameters") == [rows, rows]
    raise "expected one definition and one overload" unless definitions == [[signature]]

    # Only exact, checked strings reach the Lean source.
    slots = lambda do |list|
      "[" + list.map { |row| "(#{row.fetch("parameter").to_json}, #{row.fetch("type").to_json})" }.join(", ") + "]"
    end
    pair = rounds.fetch("parameters").map(&slots)
    "⟨true, [#{pair.join(', ')}], #{slots.call(rows)}, [(#{KEY.to_json}, #{definitions.first.to_json})]⟩"
  end

  def report(all, where, digest, trace, revision, cases = {})
    row = {
      "key" => KEY, "emitted_key" => KEY, "output" => where.fetch(KEY),
      "definitions" => all.fetch(KEY).size, "sources" => ["inference:new_shape"],
      "in_scope" => false, "status" => "verified", "unmet" => [],
      "evidence" => {
        "theorem" => THEOREM, "instance" => "verifiedConstructor",
        "checkers" => %w[ConstructorInventory ConstructorPath ConstructorSource Results.settled? VerifiedGeneration.definitions],
        "revision" => revision, "overloads" => all.fetch(KEY).first,
        "assumptions" => [
          "Pinned explicit new sites only, faithful Prism and RBS extraction",
          "Ordinary construction without external or reflective interference",
          "Normal Rails reader semantics and stable values through argument evaluation",
          "Faithful final round trace and generated files"
        ]
      }
    }
    verified = { KEY => row }
    cases.each_with_index do |(key, data), i|
      sources = if data.key?(:join)
                  ["inference:tail_call", "core:#{data[:reached].first}"]
                elsif data.key?(:arms)
                  ["inference:case_string"]
                else
                  ["inference:string_#{data.fetch(:context)}"]
                end
      verified[key] = {
        "key" => key, "emitted_key" => key, "output" => where.fetch(key),
        "definitions" => all.fetch(key).size, "sources" => sources,
        "in_scope" => false, "status" => "verified", "unmet" => [],
        "evidence" => {
          "theorem" => "Sigfactory.#{CaseReturns.rule(data)}.verified", "instance" => "verifiedResult#{i}",
          "source" => data.fetch(:source), "revision" => revision,
          "checkers" => %w[CaseReturns.scan Results.settled? VerifiedGeneration.definitions],
          "overloads" => all.fetch(key).first,
          "assumptions" => [
            "Faithful extraction of the effective Ruby definition and generated RBS",
            "Ordinary string, case and assignment semantics on normal return",
            "Faithful final round trace and generated files"
          ]
        }
      }
      if data.key?(:join)
        evidence = verified[key]["evidence"]
        evidence["checkers"] = %w[JoinReturns.check JoinProbe.observe Results.settled? VerifiedGeneration.definitions]
        evidence["core_signature"] = data[:declaration]
        evidence["assumptions"] = [
          "Pinned tail expression and faithful RBS, trace and source extraction",
          "The observed native join remains the effective target on all normal paths",
          "Native join returns a String on success, including calls with untyped operands"
        ]
      end
    end
    methods = all.keys.sort.map do |key|
      next verified.fetch(key) if verified.key?(key)

      public_key = VerifiedMethods.public_key(key)
      { "key" => public_key, "emitted_key" => public_key, "output" => where.fetch(key),
        "definitions" => all.fetch(key).size, "sources" => [], "in_scope" => false,
        "status" => "unchecked", "unmet" => ["outside_inference_witness"], "evidence" => nil }
    end
    totals = VerifiedMethods.totals(methods).slice("generated", "verified", "by_status")
    raise "inference inventory mismatch" unless totals["generated"] == all.size && totals["verified"] == verified.size

    { "format" => "inference-witness-v1", "app" => "codetriage",
      "app_revision" => "b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80",
      "revision" => revision, "switch" => "SIGFACTORY_NEW_SHAPE=1",
      "generated_sha256" => digest, "trace_sha256" => Digest::SHA256.hexdigest(trace.to_json),
      "totals" => totals, "methods" => methods }
  end
end
