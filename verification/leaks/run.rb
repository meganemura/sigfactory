# frozen_string_literal: true

# From the checkout root, run bundle exec ruby verification/leaks/run.rb
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require_relative "../../test/test_helper"
require_relative "examples"
require "tmpdir"
require "json"

def exercise(example)
  Dir.mktmpdir do |dir|
    {
      "desk.gemspec" => 'Gem::Specification.new { |s| s.name = "desk"; s.version = "1.0"; s.summary = "Desk"; s.authors = ["Nobody"]; s.files = ["lib/desk.rb"] }',
      "lib/desk.rb" => example.ruby,
      "sig/hand/desk.rbs" => example.signature,
      "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n",
      "config/sigfactory.rb" => "Sigfactory.infer_types = true\n"
    }.each do |file, text|
      path = File.join(dir, file)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
    end
    RBS::Parser.parse_signature(example.signature)
    code = "require 'desk'; exit((#{example.broken}) ? 0 : 1)"
    raise example.name unless system(RbConfig.ruby, "-I#{dir}/lib", "-e", code)

    status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--json")
    raise "#{example.name}: #{err}" unless status == 0

    rows = out.lines.map { JSON.parse(_1) }
    rows.any? { _1["path"] == "sig/hand/desk.rbs" && _1["line"] == example.line }
  end
end

cases = Examples.all
raise unless cases.size == 100 && cases.map(&:name).uniq.size == cases.size

missed = cases.reject { exercise(_1) }
missed.each { puts "Missing #{_1.name}" }
puts "#{cases.size} broken promises, #{missed.size} missing"
exit 1 unless missed.empty?
