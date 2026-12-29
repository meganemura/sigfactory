# frozen_string_literal: true

require_relative "actual_rank"

class ExtraActual < ActualRank
  def supplement(file, text)
    return :indexed if @files.include?(file)
    return :unsupported unless file.end_with?(".rb", ".rake", ".erb")
    if file.end_with?(".erb")
      return :escaped if text.include?("<%%") || text.include?("%%>")
      # Mask markup, retaining original line numbers and block structure.
      masked = text.gsub(/[^\n]/, " ")
      text.scan(/<%([#=-]?)(.*?)-?%>/m) do |kind, code|
        m = Regexp.last_match
        next if kind == "#"
        masked[m.begin(2)...m.end(2)] = code
        masked[m.end(0)-1] = ";"
      end
      text = masked
    end
    parsed = Prism.parse(text)
    return :syntax unless parsed.success?
    walk(parsed.value) do |n|
      next unless n.is_a?(Prism::CallNode)
      @by_line[[file, n.location.start_line, n.name]] << n
      @by_name[n.name] += 1
    end
    :parsed
  end

  def load_extra(root, app, paths)
    sha = git("rev-parse", "HEAD:verification/targets/#{app}").strip
    repo = ["-C", File.join(root, app)]
    blobs = {}
    git(*repo, "ls-tree", "-rz", sha).split("\0").each do |entry|
      meta, path = entry.split("\t", 2)
      blobs[path] = meta.split.last if meta.start_with?("100")
    end
    paths.uniq.to_h do |path|
      status = if @files.include?(path)
        :indexed
      elsif blobs.key?(path)
        supplement(path, git(*repo, "cat-file", "blob", blobs.fetch(path)).force_encoding("UTF-8"))
      else
        :absent
      end
      [path, status]
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  ranks = Hash.new(0)
  rank_slots(ARGV, graph_class: ExtraActual) do |g, pool, unknown, app|
    next unless unknown
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(ARGV[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    chosen = pool.select { |id| id.first == :p && rows.fetch(id).all? { diagnostic(_1) == :passed } }
    paths = chosen.to_h { |id| [id, rows[id].first[/\Athe value passed at (.+?):\d+ is untyped/, 1]] }
    status = g.load_extra(ARGV.first, app, paths.values)
    chosen.each do |id|
      kind, _, keys = g.align(id, rows[id])
      path = paths.fetch(id)
      totals[[File.extname(path), status.fetch(path), kind.to_s.end_with?("_node") ? :aligned : kind, keys.any?]] += 1
      keys.each { ranks[_1] += 1 }
    end
  end
  p totals
  p [ranks.size, ranks.values.tally, ranks.select { |_, n| n >= 10 }]
end
