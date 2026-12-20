# frozen_string_literal: true

require_relative "check_nil_association"

module CheckSafeNavigation
  module_function

  CASES = %w[cold assigned nil_name reader_error name_error].freeze
  NO_METHOD = { "raised" => "NoMethodError", "name" => "name", "receiver" => "nil", "line" => 60 }.freeze

  def check_source(text, data)
    digest = Digest::SHA256.hexdigest(text)
    raise "source mismatch" unless digest == CheckNilAssociation::APP.fetch(CheckNilAssociation::FILE) &&
      data.fetch("digest") == digest && data.fetch_values("ruby", "rails") == %w[3.4.10 8.1.4.1]
    original = text.lines[58, 3].join
    raise "unexpected edit" unless data.fetch_values("original", "edited") ==
      [original, original.sub("repo.name", "repo&.name")]
    %w[original edited].map do |version|
      source = "class Issue\n  belongs_to :repo\n" + data.fetch(version) + "end\n"
      site = FindingGaps.receivers(source, CheckNilAssociation::FILE).fetch(0)
      raise "wrong method" unless site.values_at(:key, :receiver, :outer) == %w[Issue#repo_name repo name]
      site.fetch(:safe)
    end
  end

  # Map only the finite observations in this experiment to Lean literals.
  def observation(row, scenario)
    initial = %w[cold reader_error].include?(scenario) ? "cold" : "assigned"
    raise "different initial cache" unless row.fetch("before") == initial
    state = [row.fetch("after"), *row.fetch("events")]
    allowed = %w[cold nil assigned read object name effect]
    raise "unmodeled state" unless (state - allowed).empty?
    result = case row.fetch("outcome")
             when NO_METHOD then '.raised "NoMethodError"'
             when { "returned" => nil } then ".returned none"
             when { "returned" => "sample" } then '.returned (some "sample")'
             when { "raised" => "ArgumentError", "message" => "reader failed" } then '.raised "reader failed"'
             when { "raised" => "ArgumentError", "message" => "name failed" } then '.raised "name failed"'
             else raise "unexpected outcome"
             end
    "⟨#{state.to_json}, #{result}⟩"
  end

  def proof(text, data)
    modes = check_source(text, data)
    raise "wrong navigation" unless modes == [false, true]
    source = +<<~LEAN
      import SafeNavigationChange
      open Sigfactory.SafeNavigationChange
      abbrev Obs := Observation (List String) String String
      def readCold : Obs := ⟨["nil", "read", "nil"], .returned none⟩
      def readRepo : Obs := ⟨["assigned", "read", "object"], .returned (some "repo")⟩
      def readError : Obs := ⟨["cold", "read", "effect"], .raised "reader failed"⟩
      def sendName (result : Exit String String) (effects : List String)
          (s : List String) (receiver : Option String) : Obs :=
        match receiver with
        | none => ⟨s, .raised "NoMethodError"⟩
        | some _ => ⟨s ++ ["name"] ++ effects, result⟩
      #print axioms changed_iff
      #print axioms fresh_change
      #print axioms assigned_preserved
    LEAN
    %w[before after].zip(modes).each do |version, safe|
      samples = data.fetch(version)
      raise "incomplete experiment" unless samples.keys.sort == CASES.sort
      CASES.each do |scenario|
        read = { "cold" => "readCold", "reader_error" => "readError" }.fetch(scenario, "readRepo")
        send = case scenario
               when "name_error" then 'sendName (.raised "name failed") ["effect"]'
               when "nil_name" then "sendName (.returned none) []"
               else 'sendName (.returned (some "sample")) []'
               end
        expected = observation(samples.fetch(scenario), scenario)
        source << "example : finish #{safe} #{read} (#{send}) = #{expected} := rfl\n"
      end
    end
    source
  end

  def verify(root, data)
    source = proof(File.binread(File.join(root, CheckNilAssociation::FILE)), data)
    Dir.mktmpdir do |dir|
      %w[NilAssociation SafeNavigationChange].each do |name|
        FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), dir)
      end
      file = File.join(dir, "Change.lean")
      File.write(file, source)
      runner = File.expand_path("../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
      raise log unless status.success? && !log.include?("sorryAx")
    end
    changed = CASES.select { data["before"][_1] != data["after"][_1] }
    { method: "Issue#repo_name", changed: changed, preserved: CASES - changed,
      scope: "Recorded local outcomes, association cache category, call and effect markers" }
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(CheckSafeNavigation.verify(ARGV.fetch(0), JSON.load_file(ARGV.fetch(1))))
end
