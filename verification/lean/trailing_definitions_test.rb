# frozen_string_literal: true

require "tmpdir"
require "open3"
require "yaml"

# Each fixture returns one of its two bindings. The two calls exercise
# both arities. Ruby checks the proposed result contract independently.
source = <<~RUBY
  class Probe
    def good(x = "", z) = x
    def bad(x = nil, z) = x
    def wrong(x = "", z) = z
    def last(x = "", z) = z
  end
RUBY
mod = Module.new
mod.module_eval(source)
probe = mod.const_get(:Probe).new
results = {good: String, bad: String, wrong: String, last: Integer}
valid = results.select { |key, type| [[1], ["x", 1]].all? { probe.public_send(key, *_1).is_a?(type) } }.keys
raise valid.inspect unless valid == %i[good last]

Dir.mktmpdir do |dir|
  %w[Positionals ParameterPositions TrailingOverloads TrailingDefaults].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  runner = File.expand_path("../../bin/lean-run", __dir__)
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", File.join(dir, "TrailingDefaults.lean"))
  FileUtils.mkdir_p(["lib", "sig"].map { File.join(dir, _1) })
  File.write(File.join(dir, "Steepfile"), "target :app do\n signature 'sig'\n check 'lib'\nend\n")
  File.write(File.join(dir, "lib/probe.rb"), source)
  %i[direct split generated_split fallback].each do |mode|
    methods = results.map do |name, type|
      signature = case mode
                  when :direct then "(?String x, Integer z) -> #{type}"
                  when :split then "(Integer z) -> #{type} | (String x, Integer z) -> #{type}"
                  when :generated_split
                    ["(Integer z)", "(String x, Integer z)"].map { "#{_1} ?{ (?) -> untyped } -> untyped" }.join(" | ")
                  when :fallback then "(*untyped) ?{ (?) -> untyped } -> untyped"
                  end
      "  def #{name}: #{signature}"
    end
    File.write(File.join(dir, "sig/probe.rbs"), "class Probe\n#{methods.join("\n")}\nend\n")
    %w[steep scarp].each do |checker|
      path = "#{mode}-#{checker}.yml"
      output, status = Open3.capture2e("bundle", "exec", checker, "check", "--jobs=1", "--save-expectations=#{path}", chdir: dir)
      raise output unless status.success?
      errors = results.keys.to_h { [_1, []] }
      YAML.safe_load_file(File.join(dir, path)).each do |row|
        raise row.inspect unless row.fetch("file") == "lib/probe.rb"
        row.fetch("diagnostics").each do |diag|
          n = diag.fetch("range").fetch("start").fetch("line")
          raise diag.inspect unless (2..5).cover?(n) && diag.fetch("severity") == "ERROR"
          errors.fetch(results.keys.fetch(n - 2)) << diag.fetch("code").delete_prefix("Ruby::")
        end
      end
      expected = mode == :split ? %w[MethodBodyTypeMismatch MethodParameterMismatch] : %w[MethodParameterMismatch]
      raise errors.inspect unless errors.values.all? { _1.sort == expected }
      puts "#{mode} #{checker} #{errors.transform_values { _1.sort }.inspect}"
    end
  end
end
