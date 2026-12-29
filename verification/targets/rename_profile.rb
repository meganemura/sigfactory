# frozen_string_literal: true

# Summarize obstacles without retaining source locations or names. The
# counts are potential gains only. A matching keyword is not evidence
# that all callers pass values of the same type.
require_relative "rename_counts"

module RenameProfile
  def self.region(path)
    case path
    when %r{^app/views/} then "view"
    when %r{^app/controllers/} then "controller"
    when %r{^app/models/} then "model"
    when %r{^app/helpers/} then "helper"
    when %r{^(test|spec)/} then "test"
    else "other"
    end
  end

  def self.reason(row, source)
    text = row.fetch("reason")
    case text
    when /the receiver is untyped/ then Renamable.kind_of(source)
    when /could not resolve/ then text.include?("nil") ? "nil" : "unresolved"
    when /delegate_missing_to/ then "forwarder"
    when /delegate/ then "delegate"
    when /template/ then "template"
    when /&:/ then "symbol proc"
    when /stubs|receive\(/ then "mock"
    when /scope/ then "scope"
    when /literal|spells the name/ then "literal"
    when /send\(|try\(/ then "send"
    else Refusals.kind(text)
    end
  end

  def self.group(rows, &classify)
    rows.map { |a| a.causes.map { |r, s| classify.call(r, s) }.uniq.sort.join(" + ") }.tally.sort_by { |k,n| [-n,k] }.first(40).to_h
  end

  def self.keywords(folder, dir)
    keys = Hash.new { |h,k| h[k] = [] }
    [File.join(folder,"compiled/calls.json"),File.join(dir,"calls.json")].each do |file|
      JSON.parse(File.read(file)).fetch("files").each do |f|
        Array(f["calls"]).each do |c|
          next unless %w[render render_to_string partial!].include?(c["method_name"])
          (c["keywords"] || {}).each { |k,t| keys[k] << t }
        end
      end
    end
    keys
  end

  def self.profile(folder, dir)
    rows = Renamable.read_answers(folder, dir)
    refused = rows.select { |a| RenameCounts.state(a) == "refused" }
    keys = keywords(folder, dir)
    names = rows.map { _1.target.split(/[.#]/).last }.tally
    unknown = refused.select { |a| a.blockers.all? { _1["reason"].start_with?("the receiver is untyped") } }
    views = unknown.select { |a| a.causes.all? { |r,_| region(r["path"]) == "view" } }
    typed_keys = views.count do |a|
      a.causes.all? do |_,src|
        k = src[/^parameter (\w+) of /,1] or next false
        types = keys[k].uniq
        types.one? && types.first.to_s.match?(/\A::[A-Z]\w*(::[A-Z]\w*)*\z/)
      end
    end
    {
      by_reason: group(refused) { |r, s| reason(r, s) },
      by_region: group(unknown) { |r, s| "#{region(r["path"])} #{reason(r,s)}" },
      sizes: unknown.map { _1.blockers.size }.tally,
      only_untyped: unknown.size, views: views.size, matching_keywords: typed_keys,
      single_definition: unknown.count { |a| names[a.target.split(/[.#]/).last] == 1 },
      control: rows.count { |a| RenameCounts.state(a) == "allowed" && a.assumptions.empty? },
      incomplete: JSON.parse(File.read(File.join(dir,"calls.json")))["files"].select { _1["kind"] == "ruby" && _1["status"] != "typed" }.size
    }
  end
end
if __FILE__ == $PROGRAM_NAME
  folder, dir, out = ARGV
  result = JSON.parse(File.read(out))
  result["profile"] = RenameProfile.profile(folder, dir)
  counts = File.join(File.dirname(out), "yields.jsonl")
  result["iterations"] = File.readlines(counts).map { JSON.parse(_1) }.uniq if File.file?(counts)
  File.write(out, JSON.pretty_generate(result))
end
