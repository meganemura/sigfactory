# frozen_string_literal: true

# Count the recorded immediate reason, once per emitted application slot.
# A reason alone cannot tell us what removing a guard would change.
require "json"

def family(reason)
  return "no linked decision" unless reason
  return "body: untyped call result" if reason.start_with?("the value its body ends with") && reason.include?("is untyped because the result of ")
  return "body: untyped receiver" if reason.start_with?("the value its body ends with") && reason.include?("is untyped because the receiver ")
  return "body: mutable array" if reason.start_with?("the value its body ends with") && reason.include?("because the mutable array is untyped")
  return "argument: untyped" if reason.match?(/\Athe value passed at .+:\d+ is untyped, /)
  return "assignment: untyped" if reason.match?(/\Athe value written at .+:\d+ is untyped[ ,]/)

  reason.gsub(/`[^`]*`/, "EXPR").gsub(/@\w+/, "@x").gsub(/\S+\.(?:rb|erb):\d+/, "FILE").gsub(/::[A-Z][\w:]*/, "CLASS").gsub(/\d+/, "N")
end

tables = ARGV.map do |path|
  results = JSON.parse(File.read(path))
  untyped = results.reject { _1[3] }
  warn "#{path}: #{untyped.size} of #{results.size} untyped"
  untyped.map { |kind, _, _, _, reason| [kind, family(reason)] }.tally
end
keys = tables.flat_map(&:keys).uniq
keys.map do |key|
  counts = tables.map { _1.fetch(key, 0) }
  [counts.sum, *counts, *key]
end.sort_by { [-_1.first, _1.last] }.each { puts _1.join("\t") }
