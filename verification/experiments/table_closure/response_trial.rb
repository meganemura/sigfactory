# frozen_string_literal: true

require_relative "response"
require_relative "response_probe"
require_relative "response_sources"
require "sigfactory"

abort "Dedicated offline copy required" unless Dir.pwd == "/runbox/response" &&
                                               ENV["SIGFACTORY_ALLOW_BOOT"] == "1" && ENV["RAILS_ENV"] == "test"
abort "Unknown mode" unless (ARGV - %w[--locals --initialized]).empty?
ResponseSources.verify!(Gem.loaded_specs.fetch("actionpack").full_gem_path)
project, facts, = Sigfactory::CLI.new(stdout: $stderr).send(:prepare, frozen: false)
abort "Test signatures required" unless facts&.check_tests && facts.check_templates && facts.infer_types
paths = project.checked_files.grep(%r{\A(?:test|spec)/.*\.rb\z})
files = project.call_files(paths)
routes = ResponseRoute.collect(".", files, locals: ARGV.include?("--locals"))
raise "No locations" if routes.empty?
edits = routes.transform_values(&:last)
puts "files #{edits.size} reads #{routes.values.sum { _1.first.size }}"
path = "sig/sigfactory/action_dispatch/integration/runner.rbs"
text = File.read(path)
raise "Expected one response declaration" unless text.scan(/^  def response: \(\) -> untyped$/).one?
raise "Collision" if Dir.glob("sig/**/*.rbs").any? { File.read(_1).match?(/\bshopresp\b|^class ::ActionDispatch::TestResponse\b/) }

def save(label, project, paths, rows)
  coverage = Sigfactory::Stats.call_coverage(rows).to_h
  partial = project.unchecked_sources(paths)
  coverage[:percentage] = nil unless partial.empty?
  puts JSON.generate(coverage.merge(mode: label, partial: partial.size))
  File.write("../response-#{label}.json", JSON.generate(files: rows))
end

save("original", project, paths, files)
begin
  { control: "untyped", request: "::ActionDispatch::TestResponse" }.each do |label, type|
    proposed = text.sub(/^  def response: \(\) -> untyped$/) { |line| "#{line}\n  def shopresp: () -> #{type}" }
    initialized = ARGV.include?("--initialized") && label == :request
    proposed << <<~RBS

      class ::ActionDispatch::TestResponse < ::ActionDispatch::Response
        def parsed_body: () -> untyped
        def response_parser: () -> untyped
        #{initialized ? "def cache_control: () -> ::Hash[untyped, untyped]" : ""}
      end
    RBS
    RBS::Parser.parse_signature(proposed)
    File.write(path, proposed)
    project.telling({}, in_place: edits) do
      rows = project.call_files(paths)
      save(label, project, paths, rows)
    end
    ResponseProbe.run(project, edits, paths)
  end
ensure
  File.write(path, text)
end
