# frozen_string_literal: true

# Static synthetic checker exercise only. Never execute the recursive source.
# main does not hold the rule (YieldInputs), so a run with no revision has
# nothing to test.
if ARGV.empty?
  puts "skipped: name the lib directory of a revision that has Sigfactory::YieldInputs"
  exit
end
require File.join(File.expand_path(ARGV.fetch(0)), "sigfactory")
require "tmpdir"
require "fileutils"

forwarding = "def f(...); delegate(...); http.request { |r| yield r };end"
raise "anonymous forwarding escaped" unless Sigfactory::YieldInputs.scan("a.rb" => forwarding).empty?

source = <<~RUBY
  class Probe
    private
    def relay(req)
      relay(req) do |prior|
        prior.client.request(req) { |response| yield response }
      end
    end
  end
RUBY
Dir.mktmpdir do |dir|
  File.write(File.join(dir, "Steepfile"), "target :app do\n  check 'a.rb'\n  signature 'a.rbs'\nend\n")
  lines = ["import YieldCycle", "open Sigfactory.YieldCycle Sigfactory.YieldRecheck"]
  [false, true].each do |rooted|
    text = rooted ? source.sub("prior.client", "independent") : source
    File.write(File.join(dir, "a.rb"), text)
    sites = Sigfactory::YieldInputs.scan("a.rb" => text)
    raise if sites.empty?
    [Sigfactory::Project, Sigfactory::ScarpProject].each do |engine|
      row = ["?{ (?) -> untyped }", "{ (::Net::HTTPResponse) -> untyped }"].map do |block|
        File.write(File.join(dir, "a.rbs"), <<~RBS)
          class Net::HTTPResponse
            def client: () -> ::Net::HTTP
          end
          class Probe
            def independent: () -> ::Net::HTTP
            private def relay: (::Net::HTTPRequest) #{block} -> untyped
          end
        RBS
        project = engine.new(dir)
        project.reading(["net-http"])
        results = project.results(["a.rb"])
        calls = project.calls(["a.rb"])
        answer = Sigfactory::YieldInputs.decide(sites, results, calls)
        expected = rooted || !block.start_with?("?")
        receivers = calls.select { _1.name == "request" }.map(&:receiver_type)
        raise unless receivers == [expected ? "::Net::HTTP" : "untyped"]
        raise unless answer == (expected ? {"::Probe#relay" => "::Net::HTTPResponse"} : {})
        !answer.empty?
      end
      table = "(⟨#{row.join(',')}⟩ : Table)"
      if rooted
        lines << "example : ∃ b, ∀ s n, run #{table} s (n+1) = b := (uniqueStable _).mp rfl"
      else
        lines << "example (s n) : run #{table} s n = s := selfSupport _ rfl rfl s n"
      end
      puts "#{engine} independent=#{rooted} transitions=#{row.inspect}"
    end
  end
  %w[CallerRoots YieldRecheck YieldCycle].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
