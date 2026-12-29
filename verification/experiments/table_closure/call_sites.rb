# frozen_string_literal: true

require "json"
require "fileutils"
require "prism"

# Compare the same source sites, ignoring the signature paths in receiver_chain.
def files(path)
  JSON.parse(File.read(path)).fetch("files").select { _1.fetch("kind") == "ruby" }.to_h { [_1.fetch("path"), _1] }
end

def site(call)
  call.values_at("method_name", "node", "start", "end")
end

before, after, original, dest = ARGV
base = files(before)
updated = files(after)
raise "Unequal inputs" unless !base.empty? && base.keys.sort == updated.keys.sort

changed = []
diagnostics = 0
base.each do |path, old|
  new_file = updated.fetch(path)
  diagnostics += 1 unless old["diagnostics"] == new_file["diagnostics"]
  left, right = [old, new_file].map { _1.fetch("calls", []) }
  raise "Different call sites" unless left.map { site(_1) } == right.map { site(_1) }

  left.zip(right).each do |a, b|
    next if a["return_type"] == b["return_type"]

    changed << [path, a, b]
  end
end
puts "#{base.size} Ruby files, #{diagnostics} with changed diagnostics"
puts changed.map { |path, a, b| [path.split("/").first, a["return_type"], b["return_type"]] }.tally.inspect
exit unless dest

# Generate new static checker inputs only. Never run a mutant.
Dir.mkdir(dest, 0700)
changed.group_by(&:first).each do |path, rows|
  raise "Unsafe path" unless path.match?(%r{\A(app|lib|test)/[\w/]+\.rb\z})
  lines = File.readlines(File.join(original, path))
  { "valid" => ".upcase", "invalid" => ".positive?" }.each do |variant, suffix|
    copy = lines.map(&:dup)
    rows.sort_by { |_, a, _| a.fetch("end").values_at("line", "column") }.reverse_each do |_, a, b|
      raise "Only String probes supported" unless a["return_type"] == "untyped" && b["return_type"] == "::String"

      i, col = a.fetch("end").values_at("line", "column")
      line = copy.fetch(i - 1)
      raise "Unexpected expression" unless line.ascii_only? && line[0...col].end_with?(a.fetch("method_name"))

      line.insert(col, suffix)
    end
    raise "Invalid checker input" unless Prism.parse(copy.join).success?

    output = File.join(dest, variant, path)
    FileUtils.mkdir_p(File.dirname(output))
    File.write(output, copy.join)
  end
end
