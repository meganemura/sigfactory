# frozen_string_literal: true

require_relative "setup_reads"
require "sigfactory"

abort "Dedicated offline copy required" unless Dir.pwd == "/runbox/setuptrial" &&
                                               ENV["SIGFACTORY_ALLOW_BOOT"] == "1" && ENV["RAILS_ENV"] == "test"
project, facts, = Sigfactory::CLI.new(stdout: $stderr).send(:prepare, frozen: false)
abort "Test signatures required" unless facts&.check_tests && facts.check_templates && facts.infer_types
paths = project.checked_files.grep(%r{\A(?:test|spec)/.*\.rb\z})
before = project.call_files(paths)
sites = NilSites.link(".", File.readlines("../test-roots.jsonl").map { JSON.parse(_1) }).map { _1.transform_keys(&:to_s) }
plan = SetupReads.plan(".", before, sites, assertions: ARGV == ["--assertions"])
raise "No reads" if plan.empty?

def diagnostics(files)
  files.flat_map do |file|
    file.fetch("diagnostics", []).map { [file["path"], *_1.fetch("start").values_at("line", "column"), _1.fetch("code")] }
  end.to_set
end

original = diagnostics(before)
types = {}
expected = Set.new
edits = plan.to_h do |path, matches|
  source = File.read(path)
  copy = source.b
  matches.each do |entry|
    read, msg, type = entry.values_at(:read, :message, :type)
    key = [path, msg.start_line, msg.start_character_column, "Ruby::NoMethod"]
    raise "Ambiguous target" unless original.include?(key) && expected.add?(key)
    name = "q" + types.size.to_s.rjust(read.length - 1, "0")
    raise "Collision" if source.include?(name) || name.size != read.length
    types[name] = type
    copy[read.start_offset...read.end_offset] = name
    entry[:helper] = name
  end
  copy.force_encoding(source.encoding)
  raise "Invalid edit" unless Prism.parse(copy).success?
  [path, copy]
end
puts "files #{plan.size}, reads #{expected.size}"
path = "sig/sigfactory/active_support/test_case.rbs"
saved = File.read(path)
raise "Existing helper" if Dir.glob("sig/**/*.rbs").any? { File.read(_1).match?(/\bq\d+\b/) }
begin
  [:control, :fixture].each do |mode|
    members = types.map do |name, type|
      result = mode == :control ? "(#{type} | nil)" : type
      "  def #{name}: () -> #{result}"
    end
    signature = saved.sub(/^class ::ActiveSupport::TestCase .*$/) { |line| ([line] + members).join("\n") }
    raise "Missing declaration" if signature == saved
    RBS::Parser.parse_signature(signature)
    File.write(path, signature)
    project.telling({}, in_place: edits) do
      files = project.call_files(paths)
      raise "Unpaired files" unless files.map { _1.fetch("path") }.sort == paths.sort
      messages = diagnostics(files)
      hits = files.flat_map { _1.fetch("calls", []) }.select { types.key?(_1["method_name"]) }
      raise "Missing helpers" unless hits.map { _1["method_name"] }.sort == types.keys.sort
      raise "Wrong type" unless hits.all? { |c| c["return_type"] == (mode == :control ? "(#{types[c["method_name"]]} | nil)" : types[c["method_name"]]) }
      p mode: mode, cleared: (expected - messages).size, additions: (messages - original).size,
        other_removed: (original - messages - expected).size, partial: project.unchecked_sources(paths).size
      File.write("../setup-#{mode}.json", JSON.generate(files: files))
    end
    next unless mode == :fixture
    invalid = edits.to_h do |file, text|
      changed = text.b
      plan.fetch(file).each do |entry|
        loc = entry.fetch(:message)
        name = "z" * loc.length
        raise "Unexpected message" unless changed[loc.start_offset...loc.end_offset] == entry[:method]
        changed[loc.start_offset...loc.end_offset] = name
      end
      changed.force_encoding(text.encoding)
      raise "Invalid probe" unless Prism.parse(changed).success?
      [file, changed]
    end
    project.telling({}, in_place: invalid) do
      reports = project.call_files(paths)
      fresh = diagnostics(reports)
      targets = reports.flat_map do |file|
        file.fetch("diagnostics", []).filter_map do |diag|
          next unless diag["code"] == "Ruby::NoMethod" && diag["header"].to_s.match?(/method `z+`/)
          [file["path"], *diag["start"].values_at("line", "column"), diag["code"]]
        end
      end.to_set
      p probes: expected.size, detected: (targets & expected).size, extra: (targets - expected).size,
        other_additions: (fresh - original).size, partial: project.unchecked_sources(paths).size
    end
  end
ensure
  File.write(path, saved)
end
