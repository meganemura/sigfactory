# frozen_string_literal: true

# From the checkout root, run bundle exec ruby verification/leaks/run.rb
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require_relative "../../test/test_helper"
require_relative "examples"
require "tmpdir"
require "json"

def exercise(example, subject = nil)
  Dir.mktmpdir do |dir|
    {
      "desk.gemspec" => 'Gem::Specification.new { |s| s.name = "desk"; s.version = "1.0"; s.summary = "Desk"; s.authors = ["Nobody"]; s.files = ["lib/desk.rb"] }',
      **(example.ruby.is_a?(Hash) ? example.ruby : { "lib/desk.rb" => example.ruby }),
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
    raise example.name unless system(RbConfig.ruby, "-I#{dir}/lib", "-e", code, chdir: dir)

    status, out, err = Shop.sigfactory(dir, "assumed", "--leaks", "--json")
    raise "#{example.name}: #{err}" unless status == 0

    rows = out.lines.map { JSON.parse(_1) }
    return yield(rows) if block_given?

    rows.any? { _1["path"] == "sig/hand/desk.rbs" && _1["line"] == example.line && (!subject || _1["subject"] == subject) }
  end
end

if ARGV == ["--constants"]
  require_relative "constants"
  cases = Constants.cases
  failures = cases.reject { |example| exercise(example, "item of Shop::Desk#take") }
  failures.each { puts "Missing #{_1.name}" }
  if exercise(Constants.control, "item of Shop::Desk#take")
    puts "Unexpected warning for unchanged class"
    failures << Constants.control
  end
  puts "#{cases.size} changes, 1 control, #{failures.size} mismatches"
  exit(failures.empty? ? 0 : 1)
end

if ARGV == ["--advice"]
  require_relative "advice"
  Advice.run
  exit 0
end

if ARGV == ["--outside"]
  require_relative "outside"
  cases = Outside.cases
  failures = cases.reject do |example, at|
    exercise(example) do |rows|
      sites = rows.select { _1["path"] == "sig/hand/desk.rbs" && _1["line"] == example.line && _1["subject"] == "@item of Desk" }
      at ? sites.any? { _1["at"] == at } : sites.empty?
    end
  end
  failures.each { |example, at| puts "#{example.name}: expected #{at || 'no row'}" }
  puts "#{cases.size} cases, #{failures.size} mismatches"
  exit(failures.empty? ? 0 : 1)
end

if ARGV == ["--entry"]
  require_relative "entry"
  cases = Entry.cases
  failures = cases.reject { |example, subject, expected, _| exercise(example, subject) == expected }
  failures.each { |example, _, expected, _| puts "#{expected ? 'Missing' : 'Unexpected'} #{example.name}" }
  puts "#{cases.size} definitions, #{cases.sum(&:last)} calls, #{failures.size} mismatches"
  exit(failures.empty? ? 0 : 1)
end

cases = Examples.all
raise unless cases.size == 100 && cases.map(&:name).uniq.size == cases.size

missed = cases.reject { exercise(_1) }
missed.each { puts "Missing #{_1.name}" }
puts "#{cases.size} broken promises, #{missed.size} missing"
exit 1 unless missed.empty?
