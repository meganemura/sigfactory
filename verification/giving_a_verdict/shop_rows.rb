# frozen_string_literal: true

# bundle exec ruby -W0 shop_rows.rb CHECKOUT CASEFILE PATTERN
#
# Boots one copy of the shop with what a SHOP case file writes, runs
# `sigfactory rbs` once, and prints each decided row that the pattern
# matches: a method's result, a parameter, or a variable, with its type or
# the reason it has none. bin/probe reads one row a case; this shows all.
checkout, file, pattern = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
load file

Dir.mktmpdir do |top|
  dir = File.join(top, "shop")
  FileUtils.mkdir_p(dir)
  Shop.copy(dir, database: true)
  File.write("#{dir}/config/sigfactory.rb", SHOP["config"] || "\nSigfactory.infer_types = true\n", mode: "a")
  SHOP["write"].to_h.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")); File.write("#{dir}/#{path}", text) }
  SHOP["insert"].to_a.each do |path, anchor, text|
    was = File.read("#{dir}/#{path}")
    abort "no #{anchor}" unless was.include?(anchor)
    File.write("#{dir}/#{path}", was.sub(anchor) { text + anchor })
  end
  _, out, err = Shop.sigfactory(dir, "rbs")
  puts out.lines.last(5), err[0, 1500]
  rows = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))
  %w[methods parameters variables].flat_map { rows.fetch(_1) }.each do |row|
    line = row.values_at("owner", "name", "method", "parameter", "type", "reason").compact.join(" ")
    puts line[0, 300] if line.match?(pattern)
  end
end
