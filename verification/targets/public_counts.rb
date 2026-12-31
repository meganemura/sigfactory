# frozen_string_literal: true

# What a run on a real application may publish: counts, commits, and the
# fixed words of this repository. A place in the application (a path, a
# line, a message, the name of its class or method) stays out.
#
#   ruby verification/targets/public_counts.rb log <log>          prints the lines of a log that may be public
#   ruby verification/targets/public_counts.rb summary <in> <out> writes the counts of renamable.rb's summary.json
#
# It lists what passes, never what is refused, so a number that a later
# tool adds with names in it stays out until someone lists it here. The
# Targets workflow puts every document through it before the job that made
# the document ends, since an artifact and a log of a public repository are
# public too, and keep_runs.rb does so again before a push.
require "json"
require_relative "slot_causes"

module PublicCounts
  COUNT = ->(value) { value.nil? || value == true || value == false || value.is_a?(Numeric) }
  WORD = /\A[a-z][a-z0-9_]*\z/
  COMMIT = /\A\h{7,64}\z/
  DIAGNOSTIC = /\A(Ruby|RBS|Sigfactory)::[A-Za-z]+\z/
  # The gems and folders that a count of this repository's own contracts
  # is grouped by.
  OWN = %r{\A[a-z0-9_./-]+\z}
  # The kinds of refusal_sets.rb, and the sets of them.
  KIND = /\A[a-z ]+( \+ [a-z ]+)*\z/
  # A sentence that says why a number is missing. Kpi and Slots hold them.
  SENTENCE = ->(value) { value.is_a?(String) && !value.match?(%r{::|(app|lib|test|spec|config|db)/}) }

  COUNTS = { WORD => COUNT }.freeze
  REASONS = { WORD => SENTENCE }.freeze
  BY_ID = { DIAGNOSTIC => COUNT }.freeze
  CAUSES = [{ "cause" => ->(value) { SlotCauses::PUBLIC.include?(value) }, "untyped" => COUNT, "freed_alone" => COUNT }].freeze
  SLOTS = { "by_kind" => { WORD => COUNTS }, "gamma" => COUNTS, "causes" => CAUSES, "reasons" => REASONS, WORD => COUNT }.freeze
  # Only switches used to collect calls, never an argument or a file name.
  CALL_FLAGS = [/\A--(?:exact-joins|split-arguments|narrow-ivars|narrow-values|past-nil|pattern-writes)\z/].freeze
  RENAMES = { "groups" => COUNTS, "scarp_flags" => CALL_FLAGS, WORD => COUNT }.freeze
  CHECK = { "before" => COUNTS, WORD => COUNT }.freeze

  KPI = {
    "refusals" => { "by_group" => COUNTS, "freed_if_one_kind_went_away" => { KIND => COUNT }, "reasons" => REASONS, WORD => COUNT },
    "everything_on" => { "switches" => [WORD], "reasons" => REASONS, WORD => COUNT },
    "slots" => SLOTS,
    "trust" => { "shipped_contracts_by_gem" => { OWN => COUNT }, "lean_theorems_by_part" => { OWN => COUNT }, "premises" => COUNTS,
                 "reasons" => REASONS, WORD => COUNT },
    "shop_rbs" => { "status" => WORD, WORD => COUNT },
    "verified_rbs" => { "status" => WORD, WORD => COUNT },
    "version" => COUNT,
    WORD => { "reasons" => REASONS, WORD => COUNT }
  }.freeze

  GEM = {
    "check_lines_by_id" => BY_ID, "untyped_roots" => { "nodes" => { /\A[\w()]+\z/ => COUNT } }, "own_results" => COUNTS,
    "gamma" => { "measure" => WORD, WORD => COUNT }, "slots" => SLOTS, WORD => COUNT
  }.freeze

  DOCUMENT = {
    "target" => /\A[a-z0-9_-]+\z/, "sigfactory" => COMMIT, "target_commit" => COMMIT, "target_patch" => COMMIT,
    "started" => /\A[\dTZ:-]+\z/, "ref" => %r{\A[\w./-]+\z}, "stage" => WORD, "lines_digest" => COMMIT,
    "scarp" => { "executable_override" => ->(value) { value == true },
                 "version" => /\A\d[\w.]*\z/, "flags" => [/\A--[a-z]+(-[a-z]+)*\z/] },
    # A step names a script of this repository, never a file of the app.
    "stages" => [[->(value) { value.is_a?(Numeric) || (value.is_a?(String) && value.match?(/\A[\w :.-]+\z/)) }]],
    "stopped" => [->(value) { value == log_line(value) }],
    "errors_by_id" => BY_ID, "gem" => GEM, "renamable" => RENAMES, "renamable_tests" => RENAMES,
    "full_check" => COUNTS, "full_check_tests" => COUNTS, "kpi" => KPI,
    "counted" => { "check" => { "reasons" => REASONS, WORD => COUNT }, "check_tests" => { "reasons" => REASONS, WORD => COUNT },
                   "freed_if_one_kind_went_away" => { KIND => COUNT }, WORD => COUNT },
    "comparison" => { /\A[a-z-]+\z/ => { **RENAMES, "check" => CHECK, "parameters" => COUNTS } },
    WORD => COUNT
  }.freeze

  # A premise that stopped names a conformance or a contract's file of this
  # repository, or neither, then a gem and a method of the gem. The fixed
  # words of evidence_check.rb behind it say what to read; any other reason
  # stays out, since it can name a class of the app.
  STOPPED = %r{\Apremise[ ]stopped:[ ](?:(?:\w+|[\w./-]+\.rb):[ ])?[\w.-]+[ ](?:lib|app)/[\w./-]+\.rb[ ][A-Z]\w*(?:::\w+)*[\#.][^\s:]+(?=[:\ ]|\z)
               (?::[ ](?:nobody[ ]read[ ]the[ ]body[ ]\h+|ran[ ]with[ ]a[ ]body[ ]that[ ]is[ ]not[ ]on[ ]the[ ]list))?}x
  # The step of pipeline/run.sh that failed, by its fixed name.
  STEP = /\Athe step [a-z][a-z0-9_ ]* failed\z/
  # A note of conformance_cache.rb, which stops nothing.
  NOTE = "conformance cache: "
  EXIT = /\Aexit \d+: sigfactory \h+, [\w-]+ \h+( with patch \h+)?\z/
  # A frame of this repository's own code, so a run that broke says where.
  FRAME = %r{(?<![\w-])(verification/(?!targets/[\w-]+/)|lib/sigfactory/)[\w./-]+\.rb:\d+}

  def self.of(document)
    log = document["log"]
    document = document.merge("stopped" => log(log)) if log
    pass(document, DOCUMENT)
  end

  # renamable.rb's summary.json, which a compare run joins by setting.
  def self.summary(counts) = pass(counts, DOCUMENT.fetch("comparison").values.first)

  def self.log(lines) = lines.filter_map { log_line(_1.chomp) }.uniq

  def self.log_line(line)
    return if line.start_with?(NOTE)

    line[STOPPED] || line[STEP] || line[EXIT] || line[FRAME]
  end

  # The part of a value that the form lists, or NOTHING.
  NOTHING = Object.new.freeze

  def self.pass(value, form)
    # A missing number is null beside its reason.
    return if value.nil?

    case form
    when Hash
      return NOTHING unless value.is_a?(Hash)

      value.each_with_object({}) do |(key, part), kept|
        inner = form.fetch(key) { form.find { |name, _| name.is_a?(Regexp) && name.match?(key) }&.last } or next
        found = pass(part, inner)
        kept[key] = found unless found.equal?(NOTHING)
      end
    when Array
      value.is_a?(Array) ? value.map { [_1, pass(_1, form.first)] }.reject { cut?(*_1) }.map(&:last) : NOTHING
    when Regexp then value.is_a?(String) && value.match?(form) ? value : NOTHING
    else form.(value) ? value : NOTHING
    end
  end

  # A row of a list that lost a part says nothing true any more, such as
  # a count whose cause was refused.
  def self.cut?(row, found) = found.equal?(NOTHING) || (row.is_a?(Hash) && found.size < row.size)
end

if $PROGRAM_NAME == __FILE__
  case ARGV
  in ["log", file] then puts PublicCounts.log(File.readlines(file, encoding: "UTF-8").map(&:scrub)) if File.file?(file)
  in ["summary", from, to] then File.write(to, "#{JSON.pretty_generate(PublicCounts.summary(JSON.parse(File.read(from))))}\n")
  else abort "usage: public_counts.rb log <log> | summary <summary.json> <output>"
  end
end
