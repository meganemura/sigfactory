# frozen_string_literal: true

# Join exact instance-method identities only. A missing row is not untyped.
require "rbs"
require_relative "../../targets/slots"

def candidates(file)
  rows = RBS::Parser.parse_signature(File.read(file)).last.flat_map do |decl|
    decl.members.map do |member|
      raise "Ambiguous method" unless member.kind == :instance && member.overloads.one?

      [[decl.name.to_s, member.name.to_s], member.overloads.first.method_type.type.return_type.to_s]
    end
  end
  raise "Duplicate candidate" unless rows.to_h.size == rows.size

  rows.to_h
end

# Keep the product's visibility, parameters, block, and generic binders. Only
# write a return where both the ledger and the direct declaration are untyped.
def write_changes(root, changes, output)
  members = Hash.new { |h, k| h[k] = [] }
  owners = changes.keys.map(&:first).to_set
  return Set.new if changes.empty?

  Dir.glob("sig/sigfactory/**/*.rbs", base: root).each do |file|
    text = File.read(File.join(root, file))
    next unless text.scan(/^class ::([\w:]+)/).flatten.any? { owners.include?(_1) }

    RBS::Parser.parse_signature(text).last.each do |decl|
      next unless decl.is_a?(RBS::AST::Declarations::Class)

      owner = decl.name.to_s.delete_prefix("::")
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        next unless m.kind == :instance && changes.key?([owner, m.name.to_s])

        members[[owner, m.name.to_s]] << m
      end
    end
  end
  emitted = {}
  text = +""
  changes.each do |key, type|
    next unless members[key].one?
    method = members[key].first
    next unless method.overloads.one?

    ret = method.overloads.first.method_type.type.return_type
    next unless ret.is_a?(RBS::Types::Bases::Any) && ret.location.source == "untyped"

    signature = method.location.source.dup
    start = ret.location.start_pos - method.location.start_pos
    raise "Location mismatch" unless signature[start, 7] == "untyped"

    signature[start, 7] = type
    text << "class #{key.first}\n  #{signature}\nend\n"
    emitted[key] = type
  end
  File.write(output, text)
  raise "Written results disagree" unless candidates(output) == emitted

  emitted.keys.to_set
end

def observations(path)
  lines = File.readlines(path).filter_map do |text|
    JSON.parse(text) if text.start_with?('{"')
  rescue JSON::ParserError
    nil
  end
  summary = lines.filter_map { _1["summary"] }
  raise "Missing summary" unless summary.one?
  raise "Incomplete monitoring" if lines.any? { _1["trouble"] }
  raise "Refused checks" unless summary.first.fetch("refused", 0).zero?
  raise "Incomplete checks" unless summary.first.fetch("checks") == summary.first.fetch("calls")

  observed = Set.new
  wrong = Set.new
  lines.each do |line|
    row = line["watched"]
    observed << row.fetch("name").split("#", 2) if row && row.fetch("calls").positive?
    finding = line["finding"]
    wrong << finding.fetch("method").split("#", 2) if finding && finding["kind"] == "return"
  end
  [observed, wrong]
end


# The separate ledgers include return counts even for a union with no
# unused alternatives. An early exit contributes no return value.
def normal_returns(directory, called, full)
  counts = Hash.new(0)
  Dir.glob(File.join(directory, "*.jsonl")).each do |file|
    File.foreach(file) do |line|
      row = JSON.parse(line)["narrow"]
      next unless row && row["where"] == "return"

      key = row.fetch("method").split("#", 2)
      spelling = full.fetch(key)
      raise "Different monitored type" unless row.fetch("declared") == "#{spelling} | #{spelling}"
      raise "Unexpected check" unless called.include?(key)

      counts[key] += row.fetch("calls")
    end
  end
  raise "No normal returns recorded" if counts.empty?
  puts "normal returns #{counts.values.sum} across #{counts.size} methods"

  counts.keys.to_set
end

if $PROGRAM_NAME == __FILE__
  dir, root, app, output, report, ledgers = ARGV
  facts = JSON.parse(File.read(File.join(root, ".sigfactory/facts.json")))
  raise "Wrong baseline" unless facts["infer_types"] && facts["check_templates"]
  data = Slots.without_db(JSON.parse(File.read(File.join(root, ".sigfactory/results.json"))), root)
  all = Slots.slots(data)
  results = all.select { _1.kind == "results" && !_1.singleton }.group_by { [_1.owner.delete_prefix("::"), _1.name] }
  untyped = results.select { |_, rows| rows.one? && !rows.first.typed && !rows.first.interface }.keys.to_set
  puts "#{app} slots #{all.size}, untyped #{all.count { !_1.typed && !_1.interface }}, interface #{all.count(&:interface)}, void #{all.count(&:void)}"
  puts all.group_by(&:kind).transform_values { |rows| [rows.size, rows.count { !_1.typed && !_1.interface }] }
  observed, wrong = observations(report) if report
  Dir.mkdir(output, 0700)
  full = candidates(File.join(dir, "#{app}-bool+str+int-true.rbs"))
  normal = normal_returns(ledgers, observed, full) if ledgers
  written = write_changes(root, full.select { |key, _| untyped.include?(key) }, File.join(output, "changes.rbs"))
  puts "variant A ledger_B written_B absent called returned mismatches B_returned B_mismatches"
  files = Dir.glob("#{dir}/#{app}-*.rbs").sort
  raise "Incomplete experiment" unless files.size == 16
  files.each do |file|
    rows = candidates(file)
    raise "Conflicting variants" unless rows <= full
    keys = rows.keys.to_set
    puts [File.basename(file), keys.size, (keys & untyped).size, (keys & written).size, (keys - results.keys).size,
          report && (keys & observed).size, ledgers && (keys & normal).size, report && (keys & wrong).size,
          ledgers && (keys & written & normal).size, report && (keys & written & wrong).size].join(" ")
  end
end
