# frozen_string_literal: true

require_relative "test_pairs"

module Rename
  module_function

  def edited(text, keys, preserve:)
    edits = []
    RBS::Parser.parse_signature(text).last.grep(RBS::AST::Declarations::Class).each do |decl|
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        next unless m.kind == :instance && m.visibility != :private
        key = [decl.name.to_s.delete_prefix("::"), m.name.to_s]
        next unless keys.include?(key)
        name = m.location[:name]
        raise "Unexpected method span" unless name.source == key.last
        if preserve
          replacement = m.location.source.dup
          replacement.insert(name.start_pos - m.location.start_pos, "shop_revision_")
          edits << [m.location.end_pos, "\n  #{replacement}", key]
        else
          edits << [name.start_pos, "shop_revision_", key]
        end
      end
    end
    copy = text.dup
    edits.sort_by(&:first).reverse_each { |pos, insertion, _| copy.insert(pos, insertion) }
    RBS::Parser.parse_signature(copy) unless edits.empty?
    [copy, edits.map(&:last)]
  end

  def plans(keys)
    owners = keys.map(&:first).to_set
    Dir.glob("sig/sigfactory/**/*.rbs").filter_map do |path|
      text = File.read(path)
      raise "Name collision" if text.include?("shop_revision_")
      next unless text.scan(/^class ::([\w:]+)/).flatten.any? { owners.include?(_1) }
      changed, used = edited(text, keys, preserve: false)
      next if used.empty?
      control, same = edited(text, keys, preserve: true)
      raise unless same == used
      { path: path, keys: used, original: text, changed: changed, control: control }
    end
  end

  def scan(project, paths)
    rows = project.call_files(paths)
    raise "Incomplete path list" unless rows.map { _1.fetch("path") }.sort == paths.sort
    rows
  end

  def sites(files)
    files.flat_map do |file|
      file.fetch("calls", []).filter_map do |call|
        next unless call["kind"] == "no_method"
        [file.fetch("path"), call.dig("start", "line"), call["method_name"]]
      end
    end.to_set
  end

  def diagnostics(files)
    files.flat_map do |file|
      file.fetch("diagnostics", []).map { |d| [file["path"], d.dig("start", "line"), d["code"]] }
    end.to_set
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Run in the dedicated disposable copy" unless Dir.pwd == "/runbox/rename" &&
                                                     ENV["SIGFACTORY_ALLOW_BOOT"] == "1" && ENV["RAILS_ENV"] == "test"
  require "sigfactory"
  project, facts, = Sigfactory::CLI.new(stdout: $stderr).send(:prepare, frozen: false)
  abort "Test signatures required" unless facts&.check_tests && facts.check_templates && facts.infer_types
  paths = project.checked_files.grep(%r{\A(?:test|spec)/.*\.rb\z})
  original = Rename.scan(project, paths)
  candidates = TestPairs.candidates(".", original)
  plans = Rename.plans(candidates.keys.to_set)
  used = plans.flat_map { _1.fetch(:keys) }
  raise "Missing or repeated signatures" if used.empty? || used.uniq != used
  expected = used.flat_map do |owner, method|
    candidates.fetch([owner, method]).map { |path, line| [path, line, method] }
  end.to_set
  before = Rename.sites(original)
  raise "Pre-existing missing call" unless (expected & before).empty?
  puts "Candidates #{candidates.size}, renamed #{used.size}, expected #{expected.size}, lines #{expected.map { _1.take(2) }.uniq.size}"
  begin
    %i[control changed].each do |mode|
      plans.each { |plan| File.write(plan.fetch(:path), plan.fetch(mode)) }
      project.reread
      result = Rename.scan(project, paths)
      gained = Rename.sites(result) - before
      reported = Rename.diagnostics(result) - Rename.diagnostics(original)
      lines = reported.select { _1.last == "Ruby::NoMethod" }.map { _1.take(2) }.to_set
      puts "#{mode} detected #{(gained & expected).size}, other missing #{(gained - expected).size}, new diagnostic lines #{reported.size}, expected lines flagged #{(lines & expected.map { _1.take(2) }.to_set).size}, incomplete files #{project.unchecked_sources(paths).size}"
      File.write("../#{mode}-test-calls.json", JSON.generate(files: result))
    end
  ensure
    plans.each { |plan| File.write(plan.fetch(:path), plan.fetch(:original)) }
  end
end
