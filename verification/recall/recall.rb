# frozen_string_literal: true

# Measures which share of real faults `sigfactory check` finds, by planting
# small mistakes in a copy of an app. README.md says what is planted, what
# counts, and how to run it.
#
# The boundary: places.rb knows Ruby and the kinds, this file knows the
# folder of the app and the files of a run, and the command that the caller
# gives knows how the app is checked and tested.

require "digest"
require "fileutils"
require "json"
require "optparse"
require_relative "places"
require_relative "../targets/check_counts"

module Recall
  PATTERN = "{app,lib}/**/*.{rb,erb}"

  # One test that an exception ended, as Minitest and as RSpec print it: the
  # class of the exception, then the frames.
  ENDED = /^Error:\n\S[^\n]*:\n(?<class>[A-Z][\w:]*)\b(?<rest>.*?)(?=^(?:Error|Failure):$|^bin\/rails |\z)|^ {5}(?<class>(?:[A-Z]\w*::)*[A-Z]\w*(?:Error|NotFound|Invalid)):$(?<rest>.*?)(?=^ {2}\d+\) |\z)/m

  module_function

  def sources(app)
    Dir[File.join(app, PATTERN)].sort.to_h { |path| [path.delete_prefix("#{app}/"), File.read(path, encoding: "UTF-8")] }
  end

  def plan(app, seed:, each:)
    texts = sources(app)
    names = names(texts.map { |path, text| [text, path.end_with?(".erb")] })
    random = Random.new(seed)
    all = texts.flat_map { |path, text| places(text, erb: path.end_with?(".erb"), names:, random:).map { [path, _1] } }
    by_kind = all.group_by { _1.last.kind }
    KINDS.flat_map do |kind|
      found = by_kind.fetch(kind, [])
      found.sample(each, random:).map { |path, place| row(texts.fetch(path), path, place, found.size) }
    end.each_with_index.map { |one, id| { "id" => id + 1 }.merge(one) }
  end

  def row(text, path, place, of)
    head = text.byteslice(0, place.from)
    line = head.count("\n") + 1
    after = planted(text, place)
    { "kind" => place.kind.to_s, "path" => path, "line" => line, "from" => place.from, "size" => place.size, "text" => place.text,
      "note" => place.note, "places" => of, "digest" => Digest::SHA256.hexdigest(text),
      "before" => text.lines[line - 1].to_s.strip, "after" => (after.lines[line - 1, 1 + place.text.count("\n")] || []).join.strip }
  end

  def plant(app, one)
    path = File.join(app, one.fetch("path"))
    text = File.read(path, encoding: "UTF-8")
    raise "#{one["path"]} is not the text that the plan was made from" unless Digest::SHA256.hexdigest(text) == one.fetch("digest")

    place = Place.new(kind: one.fetch("kind").to_sym, from: one.fetch("from"), size: one.fetch("size"), text: one.fetch("text"), note: nil)
    File.write(path, planted(text, place))
    yield
  ensure
    File.write(path, text) if text
  end

  def run(app, rows, out, command)
    rows.each do |one|
      dir = File.expand_path(File.join(out, one.fetch("id").to_s))
      next if File.exist?("#{dir}/done")

      FileUtils.mkdir_p(dir)
      # A command that was killed, as for lack of memory, says nothing of the
      # mistake, so the next run takes it again.
      File.write("#{dir}/done", "") if plant(app, one) { system({ "RECALL_OUT" => dir }, *command) }
    end
  end

  def json_lines(path)
    File.readlines(path, encoding: "UTF-8").map { JSON.parse(_1) }
  end

  # The tests that did not pass, each by its name with what was printed of it.
  def failed(text)
    minitest = text.scan(/^(Error|Failure):\n(\S[^\n]*):\n(.*?)(?=^(?:Error|Failure):$|^bin\/rails |\z)/m).to_h do |kind, name, detail|
      # Only failures append a location. An error can end in a similar test label.
      if kind == "Failure" && name.match?(/:\d+\]\z/)
        # Match the outer pair even when the path contains bracketed directories.
        name = name.sub(/ (?<location>\[(?:[^\[\]]++|\g<location>)*\])\z/, "")
      end
      [name, detail]
    end
    minitest.merge(text.scan(/^ {2}\d+\) ([^\n]+)\n(.*?)(?=^ {2}\d+\) |^Finished in |\z)/m).to_h)
  end

  # What the tests say of one mistake: boot, raises, wrong, or nil where
  # they say nothing and a reader has to say it. An exception that starts in a
  # test, on a value that the app gave, is the app doing something else.
  # usual names the tests that fail in the unchanged app too, as those that
  # want a network do.
  def tested(dir, usual = [])
    text = File.read("#{dir}/test.txt", encoding: "UTF-8").scrub
    summary = text[/^\d+ (?:runs|examples), .*$/]
    return "boot" unless summary && File.exist?("#{dir}/check.jsonl")
    return nil unless summary.match?(/[1-9]\d* (?:failures?|errors?)\b/)

    if usual.any?
      new = failed(text).except(*usual)
      return nil if new.empty?

      text = new.map { |name, said| "Error:\n#{name}:\n#{said}" }.join
    end
    frames = text.to_enum(:scan, ENDED).map { Regexp.last_match[:rest][/^\s+(?:# \.\/)?([\w.\/-]+):\d+/, 1] }
    frames.any? { _1&.match?(%r{\A(?:app|lib)/}) } ? "raises" : "wrong"
  end

  # A checker can stop on one file and report findings in another.
  # A stopped file can both add a row and hide the mistake.
  def incomplete?(rows) = rows.any? { _1["id"] == "Sigfactory::NotChecked" }

  def results(rows, out, base, verdicts, usual = [])
    raise ArgumentError, "the baseline check stopped" if incomplete?(base)
    said = verdicts.to_h { [_1.fetch("id"), _1.fetch("outcome")] }
    rows.filter_map do |one|
      dir = File.join(out, one.fetch("id").to_s)
      next unless File.exist?("#{dir}/done")

      # A missing check is allowed when the changed app did not boot.
      path = "#{dir}/check.jsonl"
      found = File.exist?(path) ? json_lines(path) : []
      raise ArgumentError, "check stopped for mistake #{one.fetch("id")}" if incomplete?(found)
      new = CheckCounts.extra(found, base)
      seen = tested(dir, usual)
      one.merge("outcome" => seen || said[one["id"]] || "unread", "by" => seen ? "tests" : "reader",
        "found" => new.any?, "confirmed" => new.any? { _1["confirmed_by"] }, "findings" => new)
    end
  end

  # The 95% interval of a share.
  def wilson(hits, all)
    return [0.0, 1.0] if all.zero?

    z = 1.96
    share = hits.fdiv(all)
    middle = share + z * z / (2 * all)
    half = z * Math.sqrt(share * (1 - share) / all + z * z / (4.0 * all * all))
    [middle - half, middle + half].map { _1 / (1 + z * z / all) }
  end

  def share(rows, key)
    hits = rows.count { _1[key] }
    low, high = wilson(hits, rows.size).map { (_1 * 100).round }
    { "found" => hits, "of" => rows.size, "percent" => rows.empty? ? nil : (hits * 100.0 / rows.size).round(1), "interval" => [low, high] }
  end

  # Totals alone: nothing here names a line of the app.
  def totals(results)
    real = results.select { %w[raises wrong].include?(_1["outcome"]) }
    raises = real.select { _1["outcome"] == "raises" }
    kinds = KINDS.map(&:to_s).to_h do |kind|
      own = results.select { _1["kind"] == kind }
      faults = own & real
      [kind, { "planted" => own.size, "faults" => faults.size, "found" => faults.count { _1["found"] }, "confirmed" => faults.count { _1["confirmed"] } }]
    end
    averaged = kinds.values.reject { _1["faults"].zero? }
    { "planted" => results.size, "outcomes" => results.map { _1["outcome"] }.tally,
      "all" => share(real, "found"), "all_confirmed" => share(real, "confirmed"),
      "raises" => share(raises, "found"), "raises_confirmed" => share(raises, "confirmed"),
      "average_of_kinds" => averaged.empty? ? nil : (averaged.sum { _1["found"].fdiv(_1["faults"]) } * 100 / averaged.size).round(1),
      "same_but_reported" => results.count { _1["outcome"] == "same" && _1["found"] }, "kinds" => kinds }
  end

  def main(argv)
    command = argv.shift
    rest = argv.include?("--") ? argv.slice!(argv.index("--")..).drop(1) : []
    options = { seed: 1, each: 6, part: nil, base: nil, base_tests: nil, verdicts: nil }
    OptionParser.new do |parser|
      parser.on("--seed N", Integer) { options[:seed] = _1 }
      parser.on("--each N", Integer) { options[:each] = _1 }
      parser.on("--part I/N") { options[:part] = _1.split("/").map(&:to_i) }
      parser.on("--base FILE") { options[:base] = _1 }
      parser.on("--base-tests FILE") { options[:base_tests] = _1 }
      parser.on("--verdicts FILE") { options[:verdicts] = _1 }
      parser.on("--unread") { options[:unread] = true }
      parser.on("--rows") { options[:rows] = true }
    end.parse!(argv)
    case command
    when "plan" then plan(argv.fetch(0), seed: options[:seed], each: options[:each]).each { puts JSON.generate(_1) }
    when "run"
      rows = json_lines(argv.fetch(1))
      rows = rows.select { _1["id"] % options[:part][1] == options[:part][0] % options[:part][1] } if options[:part]
      run(argv.fetch(0), rows, argv.fetch(2), rest)
    when "score"
      done = results(json_lines(argv.fetch(0)), argv.fetch(1), json_lines(options[:base] || abort("score needs --base")), options[:verdicts] ? json_lines(options[:verdicts]) : [],
        options[:base_tests] ? failed(File.read(options[:base_tests], encoding: "UTF-8").scrub).keys : [])
      if options[:unread]
        done.select { _1["outcome"] == "unread" }.each { puts JSON.generate(_1.slice("id", "kind", "path", "line", "before", "after")) }
      elsif options[:rows] then done.each { puts JSON.generate(_1) }
      else puts JSON.pretty_generate(totals(done))
      end
    else abort "usage: recall.rb plan|run|score, see README.md"
    end
  end
end

Recall.main(ARGV) if $PROGRAM_NAME == __FILE__
