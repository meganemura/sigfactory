# frozen_string_literal: true

require "open3"
require "tmpdir"
require "fileutils"
require_relative "finding_gaps"

module CheckNilAssociation
  module_function

  FILE = "app/models/issue.rb"
  APP = {
    FILE => "85a0cd0f758c66f7ac7edd534fc076e606e6cab3602472d931456e9f9af754a9",
    "app/models/repo.rb" => "693a4a351e7ccd51daf97ca45519c61f3d5b4126bb011c76c01a46e8b3c4128f",
    "db/schema.rb" => "a4bf6621c27154d5066ee79d89f79ea8dbff166ef613accf4b8fceae26972859"
  }.freeze
  IMPLEMENTATION = {
    "singular_association.rb" => "412000fdcc69c30c776196fd3732fa67aad07779675adce98692e37bf03344b8",
    "belongs_to_association.rb" => "a217b081062ba9b698714d29d2ee7d21739d133a6eb3d2fecfd4f92da75b70d5",
    "association.rb" => "6ec210a4732532a7d1e09341bf9bfae58f9c0101d94df83dbb92c1edf9f65918"
  }.freeze

  def expression(text)
    sites = FindingGaps.receivers(text, FILE).select { _1[:key] == "Issue#repo_name" }
    site = sites.first
    raise "unexpected call" unless sites.one? && site[:simple] && site[:belongs_to] &&
      site[:receiver] == "repo" && site[:outer] == "name"
    site
  end

  # These inputs come only from the syntax and pre-call observations.
  def state(before)
    raise "unexpected model" unless before.fetch("fresh") == true && before.fetch("generated") == true
    cache = case before.fetch_values("cached", "loaded", "stale", "assigned")
            when [false, nil, nil, false] then "cold"
            when [true, true, false, true] then "loadedObject"
            else raise "unsupported association cache"
            end
    "⟨.#{cache}, #{!before.fetch("key").nil?}⟩"
  end

  def proof(site, before, control)
    defined_on_nil = before.fetch("defined_on_nil")
    raise "invalid lookup" unless [true, false].include?(defined_on_nil)
    raise "lookup changed" unless before.fetch_values("defined_on_nil", "fallback") ==
                                  control.fetch_values("defined_on_nil", "fallback")
    name = site.fetch(:outer).to_json
    <<~LEAN
      import NilAssociation
      open Sigfactory.NilAssociation
      def fresh : State := #{state(before)}
      def assignedState : State := #{state(control)}
      def callShape : Send := ⟨#{site.fetch(:safe)}, #{defined_on_nil}, #{before.fetch("fallback") == "BasicObject"}⟩
      theorem repoName :
          reader fresh = .nilValue ∧ evaluate fresh callShape #{name} = .noMethod #{name} :=
        fresh_failure _ _ _ rfl rfl rfl rfl rfl
      theorem repoNameControl :
          assignedState.keyPresent = fresh.keyPresent ∧
          reader assignedState = .object ∧ evaluate assignedState callShape #{name} = .dispatch :=
        ⟨rfl, assigned _ _ _ rfl⟩
      #print axioms repoName
      #print axioms repoNameControl
    LEAN
  end

  def check_lean(source)
    Dir.mktmpdir do |dir|
      FileUtils.cp(File.expand_path("../lean/NilAssociation.lean", __dir__), dir)
      file = File.join(dir, "Check.lean")
      File.write(file, source)
      runner = File.expand_path("../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
      raise log unless status.success? && !log.include?("sorryAx")
    end
  end

  def verify(root, trace)
    raise "source mismatch" unless trace.fetch("app") == APP &&
      APP.all? { |file, digest| Digest::SHA256.file(File.join(root, file)).hexdigest == digest }
    raise "runtime mismatch" unless trace.fetch("implementation") == IMPLEMENTATION &&
      trace.fetch_values("ruby", "rails", "active_record") == %w[3.4.10 8.1.4.1 8.1.4.1]
    site = expression(File.binread(File.join(root, FILE)))
    observed, control = trace.fetch_values("observed", "control")
    certificate = proof(site, observed.fetch("before"), control.fetch("before"))
    calls = [%w[repo_name Issue], %w[repo Issue::GeneratedAssociationMethods]]
    expected = { "exception" => "NoMethodError", "name" => site[:outer], "nil_receiver" => true,
                 "file" => FILE, "line" => site[:line], "method" => "repo_name" }
    raise "unexpected failure trace" unless observed.fetch("outcome") == expected &&
      observed.fetch("events") == calls + [["reload"], ["find_target?", false], %w[target nil], %w[raise NoMethodError]]
    raise "unexpected control" unless control.fetch("events") == calls + [%w[target assigned]] &&
      control.fetch("outcome") == { "returned" => "sample" }
    check_lean(certificate)
    { status: "verified", key: site[:key], target: "CodeTriage b1041cb", location: "#{FILE}:#{site[:line]}",
      theorem: "Sigfactory.NilAssociation.fresh_failure", exception: expected,
      scope: "Direct call on a fresh Issue with an uncached repo, nil foreign key and observed ordinary dispatch" }
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(CheckNilAssociation.verify(ARGV.fetch(0), JSON.load_file(ARGV.fetch(1))))
end
