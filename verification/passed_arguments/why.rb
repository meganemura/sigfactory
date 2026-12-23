# ruby why.rb CASES NAME-PATTERN: writes the case as a project and prints parameters and results decided.
require "tmpdir"; require "json"; require "fileutils"
load File.expand_path(ARGV[0])
WT = ENV.fetch("SIGFACTORY")
CASES.select { _1[0].match?(ARGV[1] || "") }.each do |n, s, _x, _t|
  Dir.mktmpdir do |d|
    FileUtils.mkdir_p(["#{d}/lib", "#{d}/config"]); File.write("#{d}/lib/probe.rb", s)
    File.write("#{d}/probe.gemspec", "Gem::Specification.new { |s| s.name = \"probe\"; s.version = \"0\"; s.summary = \"x\"; s.authors = [\"x\"] }\n")
    File.write("#{d}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
    File.write("#{d}/Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
    out = IO.popen(["bundle", "exec", "ruby", "-I#{WT}/lib", "#{WT}/exe/sigfactory", "rbs", chdir: d, err: [:child, :out]], &:read)
    f = "#{d}/.sigfactory/results.json"
    next puts("#{n}: #{out[0, 400]}") unless File.exist?(f)
    j = JSON.parse(File.read(f))
    puts "== #{n}"
    j["parameters"].each { puts "  #{_1["owner"]}##{_1["method"]}(#{_1["parameter"]}) #{_1["type"] || _1["reason"]}" }
  end
end
