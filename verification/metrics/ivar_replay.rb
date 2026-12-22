# frozen_string_literal: true

require "json"
require "tmpdir"
require "fileutils"
require "open3"
require "prism"

# Offline counterfactuals only. No changes to the input project.
root = File.realpath(ARGV.fetch(0))
paths = %w[app/controllers/application_controller.rb app/controllers/concerns/authenticatable.rb
           app/controllers/settings_controller.rb]
names = %w[@user @edit_user]
sites = []
paths.each do |path|
  parsed = Prism.parse_file(File.join(root, path))
  raise "parse failure" unless parsed.success?
  parsed.value.breadth_first_search do |node|
    if node.is_a?(Prism::InstanceVariableWriteNode) && names.include?(node.name.to_s)
      sites << [path, node.location.start_line, node.location.start_column, node.name.to_s]
    end
    false
  end
end
raise "missing sites" if sites.empty?
plain = "::User?"
overlay = "(::User & ::User::_Unsaved)?"
Dir.mktmpdir do |dir|
  %w[app lib sig Steepfile].each { |name| FileUtils.cp_r(File.join(root, name), dir) }
  original = %w[application_controller settings_controller].to_h do |name|
    file = File.join(dir, "sig/sigfactory/#{name}.rbs")
    [file, File.read(file)]
  end
  baseline = previous = nil
  known = ->(type) { type.is_a?(String) && !type.empty? && type != "untyped" }
  { base: [nil, nil], plain: [plain, plain], split: [plain, overlay], overlay: [overlay, overlay] }.each do |label, types|
    original.each_with_index do |(file, text), index|
      raise "already declared" if text.match?(/^  #{names[index]}:/)
      lines = text.lines
      raise unless lines[1].start_with?("class ::")
      lines.insert(2, "  #{names[index]}: #{types[index]}\n") if types[index]
      File.write(file, lines.join)
    end
    output = File.join(dir, "#{label}.json")
    _, err, status = Open3.capture3("scarp", "check", "--format=json", "--calls", "--results",
                                    "--output=#{output}", chdir: dir)
    raise err unless [0, 1].include?(status.exitstatus)
    files = JSON.parse(File.read(output)).fetch("files").select { |f| f["path"].start_with?("app/", "lib/") }
    calls = {}
    writes = {}
    files.each do |f|
      path = f.fetch("path")
      f.fetch("calls").each do |c|
        key = [path, *c.values_at("start", "end", "node", "method_name")]
        raise "duplicate call" if calls.key?(key)
        calls[key] = c.fetch("receiver_type")
      end
      next unless paths.include?(path)
      f.fetch("assignments").each do |a|
        next unless names.include?(a["name"])
        key = [path, *a.fetch("start").values_at("line", "column"), a["name"]]
        raise "duplicate write" if writes.key?(key)
        writes[key] = a.fetch("type")
      end
    end
    raise "source mismatch" unless writes.keys.sort == sites.sort
    baseline ||= calls
    raise "site drift" unless calls.size == baseline.size && calls.keys.all? { baseline.key?(_1) }
    gain = calls.count { |k, v| !known.call(baseline[k]) && known.call(v) }
    lost = calls.count { |k, v| known.call(baseline[k]) && !known.call(v) }
    diagnostics = files.flat_map do |file|
      file.fetch("diagnostics").map { |row| [file.fetch("path"), *row.values_at("start", "end", "code")] }
    end.tally
    previous ||= diagnostics
    delta = lambda do |left, right|
      left.flat_map { |key, count| [key.last] * [count - right.fetch(key, 0), 0].max }.tally
    end
    puts JSON.generate(added: delta.call(diagnostics, previous), removed: delta.call(previous, diagnostics), label:, sites: calls.size, gain:, lost:, diagnostics: files.sum { _1.fetch("diagnostics").size },
                       writes: sites.map { |k| [k, writes[k]] })
    $stdout.flush
  end
end
