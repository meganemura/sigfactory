# frozen_string_literal: true

require "fileutils"
require "open3"
require "json"
require "rbconfig"

# Controlled text-only experiment. Never boot a target or load its config.
module MemoPaired
  extend self
  EXE = File.expand_path("../../exe/sigfactory", __dir__)

  def generate(root, out, mode)
    Dir.mkdir(out)
    File.write(File.join(out, "probe.gemspec"), "Gem::Specification.new { |s| s.name = 'probe' }\n")
    paths = Dir.glob("{app,lib}/**/*.rb", base: root).sort
    raise "empty target" if paths.empty?
    paths.each do |path|
      dest = File.join(out, "lib", path)
      FileUtils.mkdir_p(File.dirname(dest))
      FileUtils.copy_file(File.join(root, path), dest)
    end
    File.write(File.join(out, "mode"), mode.to_s)
    env = { "SIGFACTORY_IVAR_MEMO" => mode.to_s }
    [%w[init], %w[rbs], %w[stats --json]].each do |args|
      if args.first == "rbs"
        File.write(File.join(out, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      end
      # Command-line -r runs before Bundler in RUBYOPT. Load the trace
      # after setup so the default JSON gem cannot displace the locked one.
      trace = File.expand_path("memo_trace.rb", __dir__)
      stdout, stderr, status = Open3.capture3(env, RbConfig.ruby, "-e", "require ARGV.shift; load ARGV.shift", trace, EXE, *args, chdir: out)
      File.write(File.join(out, "#{args.first}.log"), stderr)
      raise "#{args.first} failed in #{out}" unless status.success?
      File.write(File.join(out, "stats.json"), stdout) if args.first == "stats"
    end
    JSON.parse(File.read(File.join(out, "stats.json")))
  end
end

if $PROGRAM_NAME == __FILE__
  root, out, mode = ARGV
  abort "usage: ROOT NEW_FOLDER 0|1" unless ARGV.size == 3 && %w[0 1].include?(mode)
  puts JSON.pretty_generate(MemoPaired.generate(root, out, mode))
end
