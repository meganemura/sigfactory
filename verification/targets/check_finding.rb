# frozen_string_literal: true

require "digest"
require "json"
require "open3"
require_relative "finding_candidates"
require "tmpdir"
require "fileutils"

module CheckFinding
  PIN = "693a4a351e7ccd51daf97ca45519c61f3d5b4126bb011c76c01a46e8b3c4128f"
  FALLBACK = [%w[call ActiveRecord::AttributeMethods], %w[call ActiveModel::AttributeMethods],
              %w[c_call BasicObject]].freeze
  module_function

  def expression(text)
    sites = FindingCandidates.extract(text, "").select { _1["key"] == "Repo#repo_path" }
    raise "expected bare path" unless sites.one? && sites.first.values_at("prefix", "arg") == %w[repos path]
    ["path", "File.join", sites.first.fetch("line")]
  end

  # Derive the lookup independently of the exception name and backtrace.
  def lookup(sample)
    snapshot = sample.fetch("lookup")
    flags = snapshot.values_at("defined", "generated", "matched", "responds")
    raise "invalid lookup flags" unless flags.all? { _1 == true || _1 == false }
    raise "receiver not ready" unless snapshot.fetch(snapshot.key?("ready") ? "ready" : "file") == true
    flags.take(3) + [flags.last || snapshot.fetch("handlers") != FALLBACK.map(&:last)]
  end

  def verify(text, evidence)
    arg, outer, line = expression(text)
    raise "wrong pinned source" unless Digest::SHA256.hexdigest(text) == PIN && evidence.fetch("digest") == PIN
    check(arg, outer, line, "repos", evidence).merge(key: "Repo#repo_path", call: "Repo.new.repo_path",
      target: "CodeTriage b1041cb", location: "app/models/repo.rb:#{line}")
  end

  def sequence_proof(steps, arg, outer, readers)
    bound = []
    terms = steps.map do |kind, *names|
      arity = { "bind" => 1, "copy" => 2, "literal" => 0, "read" => 1 }.fetch(kind)
      raise "invalid step" unless names.size == arity && names.all? { _1.match?(/\A[a-z_]\w*\z/) }
      bound.unshift(names.first) if %w[bind copy].include?(kind)
      [".#{kind}", *names.map(&:to_json)].join(" ")
    end
    if readers
      actions = terms.map { |step| "⟨none, #{step}⟩" }
      readers.each do |info|
        i = info.fetch("step")
        kind, name = info.fetch("body")
        body = case kind
               when "literal" then ".literal"
               when "ivar" then "(.ivar #{name.to_json})"
               else raise "unsupported reader"
               end
        actions[i] = "⟨some #{body}, #{terms.fetch(i)}⟩"
      end
      return <<~LEAN
        def actions : List Action := [#{actions.join(", ")}]
        theorem missingRead :
            actions.foldlM execute ([], observed) = some (#{bound.to_json}, observed) ∧
            ∀ rest, runReaders actions #{arg.to_json} #{outer.to_json} observed rest = .missing #{arg.to_json} :=
          readers_missing _ _ _ _ #{bound.to_json} rfl rfl rfl rfl
      LEAN
    end
    <<~LEAN
      def steps : List Step := [#{terms.join(", ")}]
      theorem missingRead : ∀ rest, run steps #{arg.to_json} #{outer.to_json} observed rest = .missing #{arg.to_json} :=
        sequence_missing _ _ _ _ #{bound.to_json} rfl rfl rfl
    LEAN
  end

  def check(arg, outer, line, prefix, evidence, steps: nil, readers: nil)
    observed = evidence.fetch("observed")
    control = evidence.fetch("control")
    if readers
      expected = readers.map { _1.slice("name", "definition").merge("lookup" => observed.fetch("lookup")) }
      raise "reader order or lookup changed" unless observed.fetch("returns") == expected
    end
    flags = lookup(observed)
    raise "lookup can resolve" if flags.any?
    if prefix.nil?
      unless observed.dig("lookup", "ready") == true && control.dig("lookup", "ready") == true &&
             control.dig("lookup", "defined") == true && control.fetch("intercepted") == arg
        raise "argument control failed"
      end
    elsif observed.dig("lookup", "file") != true
      raise "unexpected File binding"
    elsif !(control.dig("lookup", "defined") == true && control.fetch("events") == [%w[c_call join]] &&
           control.fetch("outcome") == { "returned" => File.join(prefix, "sample") })
      raise "control did not reach join"
    end
    expected = { "exception" => "NameError", "name" => arg, "receiver" => true, "line" => line }
    raise "runtime disagreement" unless observed.fetch("outcome") == expected && observed.fetch("events") == FALLBACK

    Dir.mktmpdir do |dir|
      FileUtils.cp(File.expand_path("../lean/MissingArgument.lean", __dir__), dir)
      file = File.join(dir, "Finding.lean")
      proof = if steps
                sequence_proof(steps, arg, outer, readers)
              else
                <<~LEAN
                  theorem missingRead :
                      evaluate true #{arg.to_json} #{outer.to_json} observed = .missing #{arg.to_json} ∧
                      ∀ name, evaluate true #{arg.to_json} #{outer.to_json} observed ≠ .dispatch name :=
                    before_dispatch _ _ _ _ rfl rfl
                LEAN
              end
      File.write(file, <<~LEAN)
        import MissingArgument
        open Sigfactory.MissingArgument
        def observed : Lookup := ⟨#{flags.join(", ")}⟩
        #{proof}
        #print axioms missingRead
      LEAN
      runner = File.expand_path("../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
      raise log unless status.success? && !log.include?("sorryAx")
    end
    theorem = steps ? "sequence_missing" : "before_dispatch"
    theorem = "readers_missing" if readers
    { status: "verified", before: outer,
      theorem: "Sigfactory.MissingArgument.#{theorem}", evidence: evidence,
      scope: "Direct invocation on a fresh test object with the observed stable lookup and ordinary bare-call semantics" }
  end
end

if $PROGRAM_NAME == __FILE__
  text = File.binread(File.join(ARGV.fetch(0), "app/models/repo.rb"))
  puts JSON.pretty_generate(CheckFinding.verify(text, JSON.load_file(ARGV.fetch(1))))
end
