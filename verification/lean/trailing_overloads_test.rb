# frozen_string_literal: true

require "tmpdir"
require "open3"
require "yaml"
require "fileutils"

# Synthetic call sites only. Ruby binding supplies the oracle, and the
# predicate checks the proposed argument contract after binding.
class Probe
  def self.one(x = "", z) = x.is_a?(String) && z.is_a?(Integer)
  def self.two(a, x = "", y = :s, z) = a.is_a?(Integer) && x.is_a?(String) && y.is_a?(Symbol) && z.is_a?(Integer)
end

cases = {}
{one: 3, two: 5}.each do |name, max|
  (0..max).each do |size|
    [1, "x", :s].repeated_permutation(size) do |args|
      code = "Probe.#{name}(#{args.map(&:inspect).join(', ')})"
      cases[code] = begin
        Probe.public_send(name, *args)
      rescue ArgumentError
        false
      end
    end
  end
end
signatures = {
  direct: ["(?String x, Integer z)", "(Integer a, ?String x, ?Symbol y, Integer z)"],
  split: ["(Integer z) -> void | (String x, Integer z)",
          "(Integer a, Integer z) -> void | (Integer a, String x, Integer z) -> void | (Integer a, String x, Symbol y, Integer z)"]
}
Dir.mktmpdir do |dir|
  %w[Positionals ParameterPositions TrailingOverloads].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  runner = File.expand_path("../../bin/lean-run", __dir__)
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", File.join(dir, "TrailingOverloads.lean"))
  FileUtils.mkdir_p(["lib", "sig"].map { File.join(dir, _1) })
  File.write(File.join(dir, "Steepfile"), "target :app do\n signature 'sig'\n check 'lib'\nend\n")
  File.write(File.join(dir, "lib/probe.rb"), cases.keys.join("\n") + "\n")
  signatures.each do |kind, (one, two)|
    File.write(File.join(dir, "sig/probe.rbs"), "class Probe\n def self.one: #{one} -> void\n def self.two: #{two} -> void\nend\n")
    %w[steep scarp].each do |checker|
      path = "#{kind}-#{checker}.yml"
      output, status = Open3.capture2e("bundle", "exec", checker, "check", "--jobs=1", "--save-expectations=#{path}", chdir: dir)
      raise output unless status.success?
      rows = YAML.safe_load_file(File.join(dir, path))
      raise rows.inspect unless rows.one? && rows.first.fetch("file") == "lib/probe.rb"
      errors = rows.first.fetch("diagnostics").map do |diag|
        raise diag.inspect unless diag.fetch("severity") == "ERROR" && diag.fetch("code").start_with?("Ruby::")
        diag.fetch("range").fetch("start").fetch("line")
      end.uniq
      mismatch = cases.each_with_index.filter_map { |(code, ok), i| [code, ok] if errors.include?(i + 1) == ok }
      puts "#{kind} #{checker}: #{cases.size} calls, #{mismatch.count(&:last)} valid rejected, #{mismatch.count { !_1.last }} invalid accepted"
      raise mismatch.take(4).inspect if kind == :split && mismatch.any?
    end
  end
end
