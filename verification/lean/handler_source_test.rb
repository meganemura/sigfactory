# frozen_string_literal: true

require_relative "handler_source"
require_relative "selector_replay"

lines = ["import HandlerSource", "open Sigfactory.HandlerSource Sigfactory.GuardedHandler"]
base = Class.new { private def method_missing(name, *args) = :forwarded }
template = "def method_missing(key, *xs); return :local if key == :echo && xs.empty?; super; end"
["xs.empty?", "xs.length == 1", "xs.size == 2"].each do |guard|
  src = template.sub("xs.empty?", guard)
  key, test = HandlerSource.extract(src) || raise
  obj = Class.new(base) { class_eval(src) }.new
  %i[echo other].product([[], [nil], [false], [1, 2], [1, 2, 3]]).each do |name, args|
    outcome = obj.public_send(name, *args)
    raise unless %i[forwarded local].include?(outcome)
    lines << %Q(#guard handles (lower "#{key}" #{test}) "#{name}" #{args.size} == #{outcome == :local})
  end
end
bad = ["xs.any?", "xs.size != 1", "xs.length == -1", "key.empty?", "xs.shift", "xs.size == 1 || true"].map do |expr|
  template.sub("xs.empty?", expr)
end
bad.concat([template.sub("super", "super()"), template.sub("super", "xs.clear; super"),
  template.sub("if", "unless"), template.sub("*xs", "*xs, **kw"),
  template.sub("key ==", "xs =="), template.sub("&&", "||"), template.sub(":local", "work()")])
bad.each { |src| raise if HandlerSource.extract(src) }
SelectorReplay.verify(lines)
puts "#{lines.size - 2} observations, #{bad.size} rejected forms"
