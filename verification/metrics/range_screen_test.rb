# frozen_string_literal: true

require_relative "range_screen"

# Run mutations only in disposable Ruby processes.
[
  "k = :at; Time.singleton_class.define_method(k) { |i| i.to_s }",
  "Time.define_singleton_method(:at) { |i| i.to_s }",
  "Time.singleton_class.send(:define_method, :at) { |i| i.to_s }",
  "Time.singleton_class.class_eval { define_method(:at) { |i| i.to_s } }",
  "class << Time; alias_method :at, :utc; end",
  "Time.singleton_class.prepend(Module.new { def at(i); i.to_s; end })",
  "Time.define_singleton_method(:other) { 0 }",
  "class Time; def at; end; end"
].each_with_index do |source, index|
  out, status = Open3.capture2(RbConfig.ruby, "-e", "old = Time.method(:at)\n#{source}\nputs(old != Time.method(:at))")
  raise unless status.success? && %w[true false].include?(out.strip)
  changed = out.strip == "true"
  hits = RangeScreen.counts("probe.rb" => source).fetch(:overlaps)
  raise "case #{index}" unless changed == (index < 6) && hits.fetch("Time.at").positive? == changed
end
puts "Six direct changes and two controls checked"
