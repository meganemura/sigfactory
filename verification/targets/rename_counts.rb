# frozen_string_literal: true

# Compare the same definitions on the same checked tree with several editors.
# Keep decisions per method only on the disposable runner.
require_relative "renamable"

module RenameCounts
  def self.state(answer)
    return "missing" if answer.renamable.nil?
    return "fixed" if Refusals.fixed?(answer)
    return "refused" unless answer.renamable
    return "gems" if answer.assumptions.any? { _1["reason"].start_with?(Renamable::ON_GEMS) }

    "allowed"
  end

  def self.count(run, directory, previous = nil)
    answers = Renamable.read_answers(run, directory)
    stats = Renamable.count(answers)
    now = answers.to_h { [_1.target, state(_1)] }
    raise "duplicated or incomplete results" unless now.size == answers.size && stats.fetch("tydy_failed").zero?
    first = previous || now
    raise "different questions" unless first.keys.sort == now.keys.sort

    counts = stats.slice("asked", "fixed_names", "free_renamable", "renamable", "renamable_with_other_assumptions", "renamable_on_gems", "tydy_failed")
    counts["changes"] = now.map { |k, v| [first.fetch(k), v].join(" to ") }.tally
    counts["scope_cases"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused" && a.blockers.any? { _1["reason"].start_with?("scope defines ") }
      next "other blockers" if a.blockers.any? { !_1["reason"].start_with?("scope defines ") }

      a.target.include?("#") ? "instance" : "class"
    end.tally
    counts["nil_cases"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused"
      next unless a.blockers.all? { |r| r.fetch("reason").match?(/could not resolve .*nil/) }

      a.blockers.map do |r|
        case r["fix"]
        when /may make nil answer/ then "wider mixin"
        else "other"
        end
      end.uniq.sort.join(" + ")
    end.tally
    counts["all_blockers"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused"

      a.causes.map do |row, source|
        case row.fetch("reason")
        when /the receiver is untyped/ then Renamable.kind_of(source)
        when /could not resolve/ then "unresolved"
        else Refusals.kind(row.fetch("reason"))
        end
      end.uniq.sort.join(" + ")
    end.tally
    calls = JSON.parse(File.read(File.join(directory, "calls.json"))).fetch("files").to_h { [_1.fetch("path"), _1["calls"] || []] }
    counts["capture_pair"] = calls.values.flatten.filter_map do |c|
      next unless c["method_name"] == "capture2e" && c["receiver_type"] == "singleton(::Open3)"
      result = c["return_type"] == "[::String, ::Process::Status]" ? "pair" : "other"
      [c["kind"] == "typed" ? "typed" : "not typed", result].join(" ")
    end.tally
    counts["sole_cause"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused"
      causes = a.causes.map do |r, detail|
        reason = r.fetch("reason")
        case reason
        when /the receiver is untyped/
          where = case r["path"].to_s
                  when %r{\Aapp/views/} then "template"
                  when %r{\Aapp/models/} then "model"
                  when %r{\Aapp/controllers/} then "controller"
                  when %r{\A(spec|test)/} then "test"
                  else "other"
                  end
          library = detail[/[#.](find_by!?|find|where|first!?|last!?|each|select|map|fetch|new|all|current|build|create!?|to_a|\[\])(?:\s|\z)/, 1]
          [where, Renamable.kind_of(detail), library].compact.join(" ")
        when /could not resolve.*nil/ then "nullable"
        when /could not resolve.*no_method/ then "missing method"
        when /could not resolve/ then "overload error"
        when /scope defines/ then "model scope"
        when /the interface .*::_View#/ then "view interface"
        when /the interface/ then "other interface"
        when /view path/ then "view paths"
        when /receive\(/ then "stub"
        when /by a literal/
          case reason
          when /\A(?:send|public_send|__send__)\(/ then "send"
          when /\Adelegate\(/ then "delegate"
          when /\Astub\(/ then "old stub"
          else "another literal"
          end
        when /calls the method by name/ then "symbol block"
        when /as an action/ then "action"
        when /compiler made/ then "generated"
        when /no type checker|did not read/ then "unchecked"
        when /call reaches/ then "overlap"
        when /route/ then "route"
        when /argument may select/ then "overloaded receiver"
        else "other"
        end
      end.uniq
      causes.one? ? causes.first : "mixed"
    end.tally
    counts["overloads"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused"
      hits = a.blockers.filter_map do |r|
        decl = r["reason"].to_s[/an untyped argument may select another result of (.+) before /, 1]
        next unless decl
        name = decl.split(/[#.]/).last
        group = %w[find find_by find_by! find_by_sql first last sum [] fetch select map join format where create new read to_s].include?(name) ? name : "another"
        path = r["path"].to_s
        file = path.end_with?(".erb") ? "template" : path.end_with?(".rb") ? "ruby" : "other"
        near = calls.fetch(path, []).select { Array(_1["method_decls"]).include?(decl) }
        site = near.select { _1.dig("start", "line") == r["line"] }
        site = near if site.empty? && near.size == 1
        nodes = site.flat_map { Array(_1["arguments"]) }.filter_map do |arg|
          next "entry" if arg["entries"].is_a?(Hash) && arg["entries"].values.any? { _1.to_s.include?("untyped") }
          next "element" if arg["type"] != "untyped" && arg["type"].to_s.include?("untyped")
          next unless arg["type"] == "untyped"
          %w[lvar send begin if csend ivar call splat hash kwargs].include?(arg["node"]) ? arg["node"] : "other"
        end
        nodes << "keywords" if site.any? { _1["keywords"].is_a?(Hash) && !_1["keywords"].empty? }
        nodes << "spread" if site.any? { Array(_1["keyword_splats"]).any? }
        [group, file, nodes.uniq.sort.join("/")].join(" ")
      end
      next if hits.empty?
      [first.fetch(a.target), hits.length == a.blockers.length ? "alone" : "among others", hits.uniq.sort.join(" + ")].join(" ")
    end.tally
    counts["nil_sources"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused" && a.blockers.all? { _1["reason"].match?(/could not resolve .*nil/) }
      a.blockers.map do |r|
        point = r["fix"].to_s.split(" may make nil answer", 2).first.to_s
        next "none" unless point.match?(/:\d+\z/)
        path = point.sub(/:\d+\z/, "")
        next "script" if File.extname(path).empty?
        next "task" if path.end_with?(".rake")
        next "hidden" if path.start_with?(".")
        "ordinary"
      end.uniq.sort.join(" + ")
    end.tally
    # Group by the source of a missing type before throwing away paths
    # and names. A method counts as a gain from one source only when no
    # other reason is left. Count mixed reasons separately.
    same = Hash.new { |h, key| h[key] = [0, 0] }
    answers.each do |answer|
      next unless now.fetch(answer.target) == "refused"

      roots = answer.causes.map do |row, detail|
        next unless row.fetch("reason").include?("the receiver is untyped")
        kind = Renamable.kind_of(detail)
        next if kind == "other"
        [kind, detail]
      end.uniq
      roots.compact.each do |key|
        entry = same[key]
        entry[0] += 1
        entry[1] += 1 if roots.one?
      end
    end
    counts["common_sources"] = same.map { |(kind, _detail), (affected, alone)| [kind, affected, alone] }
                                   .sort_by { |kind, affected, alone| [-alone, -affected, kind] }.first(16)
    counts["literal_checks"] = answers.filter_map do |a|
      next unless now.fetch(a.target) == "refused"
      seen = a.blockers.map do |r|
        case r.fetch("reason")
        when /\A(?:send|__send__|public_send|method)\(/ then "dispatch"
        when /\A(?:stubs|expects|stub|receive)\(/ then "double"
        when /\Adelegate\(/ then "delegate"
        end
      end.uniq
      next if seen.compact.empty?
      [seen.compact.sort.join("+"), seen.include?(nil) ? "mixed" : "only"].join(" ")
    end.tally
    [counts, now]
  end
end

if $PROGRAM_NAME == __FILE__
  run, file, *paths = ARGV
  base = nil
  rows = {}
  paths.each do |path|
    counts, answers = RenameCounts.count(run, path, base)
    rows[File.basename(path)] = counts
    base ||= answers
  end
  File.write(file, JSON.pretty_generate(rows))
end
