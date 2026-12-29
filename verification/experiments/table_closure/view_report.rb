# frozen_string_literal: true

require "json"

manifest = JSON.parse(File.read(ARGV.shift)).map { |path, line, _, _| [path, line] }.tally
prior = nil
ARGV.each do |log|
  files = JSON.parse(File.read(log)).fetch("files").select { _1["kind"] == "ruby" }
  raise "Incomplete scan" unless files.all? { _1["status"] == "typed" && _1.fetch("unchecked").empty? }
  original = files.select { _1["path"].start_with?("viewprobe/original/") }
  raise "No originals" if original.empty?
  diagnostics = original.to_h do |file|
    [file.fetch("path"), file.fetch("diagnostics").map { _1.values_at("start", "end", "code", "header") }.tally]
  end
  prior ||= diagnostics
  raise "Different sources" unless prior.keys.sort == diagnostics.keys.sort

  plus = minus = 0
  prior.each do |path, left|
    right = diagnostics.fetch(path)
    (left.keys | right.keys).each do |key|
      difference = right.fetch(key, 0) - left.fetch(key, 0)
      plus += difference if difference.positive?
      minus -= difference if difference.negative?
    end
  end
  puts "#{original.size} originals, added #{plus}, removed #{minus}"
  %w[invalid valid].each do |kind|
    method = kind == "invalid" ? "missing_shop_operation" : "to_s"
    calls = []
    failures = 0
    prefix = "viewprobe/#{kind}/"
    files.select { _1["path"].start_with?(prefix) }.each do |file|
      path = file.fetch("path").delete_prefix(prefix)
      file.fetch("calls").each do |c|
        next unless c["method_name"] == method
        place = [path, c.dig("start", "line")]
        next unless manifest.key?(place)
        calls << place
      end
      failures += file.fetch("diagnostics").count do |d|
        d["code"] == "Ruby::NoMethod" && d.dig("call", "method_name") == method &&
          manifest.key?([path, d.dig("start", "line")])
      end
    end
    raise "Missing or ambiguous probe" unless calls.tally == manifest
    puts "#{kind} #{failures}/#{calls.size} missing methods"
  end
end
