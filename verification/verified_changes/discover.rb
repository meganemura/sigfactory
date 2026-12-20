# frozen_string_literal: true

require_relative "owned_results"

module VerifiedChanges
  RULES = [GsubBang].freeze
  module_function

  def discover(root, rule)
    files = Dir.glob("{app,lib}/**/*.rb", base: root).sort
    raise ArgumentError, "no app or lib Ruby sources under #{root}" if files.empty?
    skipped = Hash.new(0)
    audit = OwnedResults.new
    candidates = files.flat_map do |path|
      file = File.join(root, path)
      raise ArgumentError, "expected regular source file: #{path}" if File.symlink?(file) || !File.file?(file)
      source = File.read(file)
      audit.scan(path, source)
      rule.scan(path, source, skipped)
    end
    evidence, extra = audit.finish(skipped)
    candidates.concat(extra)
    { receivers: evidence, app: File.basename(File.expand_path(root)), files: files.length,
      calls: candidates.size + skipped.values.sum, skipped: skipped, candidates: candidates }
  end

  def report(roots)
    RULES.map do |rule|
      { rule: rule::RULE, apps: roots.map { discover(_1, rule) } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby discover.rb RAILS_ROOT [RAILS_ROOT ...]" if ARGV.empty?
  puts JSON.pretty_generate(VerifiedChanges.report(ARGV))
end
