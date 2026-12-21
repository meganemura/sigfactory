# frozen_string_literal: true

require_relative "../../lib/sigfactory"

module MemoCompare
  extend self

  def reason(text)
    case text
    when /may replace it/ then :replaceable
    when /untyped because the result of/ then :callee
    when /untyped because the receiver/ then :receiver
    when /untyped because the mutable/ then :mutable
    when /the checker read no def/ then :no_definition
    when /a local it reads/ then :local
    when /is untyped \(the def/ then :expression
    when nil then :no_reason
    else :other
    end
  end

  def read(dir)
    stats = JSON.parse(File.read(File.join(dir, "stats.json")))
    files = Dir.glob("lib/**/*.rb", base: dir).sort.to_h { |f| [f, File.read(File.join(dir, f))] }
    rbs = Dir.glob("sig/**/*.rbs", base: dir).sort.map { |f| File.read(File.join(dir, f)) }
    keys = Sigfactory::Stats.defined_methods(files, hooks: Sigfactory::Workspace::HOOKS)
    typed = keys & Sigfactory::Stats.typed_method_keys(rbs)
    raise "inconsistent scope" unless stats.fetch("type_coverage").values_at("typed", "total", "files") ==
                                      [typed.size, keys.size, files.size]
    calls = stats.fetch("call_coverage")
    raise "partial calls" if calls.fetch("incomplete") || calls.fetch("files") != files.size
    rows = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods")
    by_key = rows.group_by { |r| r.fetch("owner").delete_prefix("::") + (r.fetch("singleton") ? "." : "#") + r.fetch("name") }
    [files, keys, typed, calls, by_key]
  end

  def sites(dir, summary)
    data = JSON.parse(File.read(File.join(dir, "call-sites.json")))
    actual = Sigfactory::Stats.call_coverage(data)
    raise "inconsistent calls" unless [actual.typed, actual.error, actual.total] == summary.values_at("typed", "error", "total")
    result = {}
    data.each do |file|
      file.fetch("calls").each do |call|
        key = [file.fetch("path"), *call.values_at("start", "end", "method_name", "node")]
        raise "ambiguous call" if result.key?(key)
        result[key] = call.fetch("kind")
      end
    end
    result
  end

  def compare(off, on)
    raise "wrong switch pair" unless [off, on].map { File.read(File.join(_1, "mode")) } == %w[0 1]
    files, keys, before, a, earlier = read(off)
    fresh, targets, after, b, later = read(on)
    raise "different source or call totals" unless files == fresh && keys == targets && a.fetch("total") == b.fetch("total")
    left = sites(off, a)
    right = sites(on, b)
    raise "different call sites" unless left.keys.to_set == right.keys.to_set
    transitions = left.filter_map { |key, v| "#{v}/#{right[key]}" if v != right[key] }.tally
    gained = after - before
    losses = before - after
    reasons = (keys - after).map do |key|
      rows = later.fetch(key, [])
      rows.one? ? reason(rows.first["reason"]) : :unmatched
    end
    { files: files.size, methods: keys.size, typed: [before.size, after.size],
      gained: gained.size, lost: losses.size,
      prior_memo_text: gained.count { |key| earlier.fetch(key, []).any? { _1["reason"].to_s.include?("||=") } },
      calls: a.fetch("total"), checked: [a.fetch("typed"), b.fetch("typed")],
      transitions: transitions, errors: [a.fetch("error"), b.fetch("error")], remaining: reasons.tally }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: OFF ON" unless ARGV.size == 2
  puts JSON.pretty_generate(MemoCompare.compare(*ARGV))
end
