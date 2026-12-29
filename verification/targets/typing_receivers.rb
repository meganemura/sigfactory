# frozen_string_literal: true

# Compare two calls.json files from renamable.rb on identical Ruby sources.
# A receiver counts as known under the same rule as sigfactory stats.
require_relative "../metrics/call_gap"
require_relative "../../lib/sigfactory/stats"

module TypingReceivers
  module_function

  def read(path)
    files = JSON.parse(File.read(path)).fetch("files").select { _1["kind"] == "ruby" }
    raise ArgumentError, "Missing Ruby files" if files.empty?
    raise ArgumentError, "Duplicate Ruby paths" unless files.uniq { _1.fetch("path") }.size == files.size

    unread = files.count { _1["status"] != "typed" }
    raise ArgumentError, "#{unread} unread Ruby files. Check signature diagnostics and loaded libraries." if unread.positive?

    files.to_h { [_1.fetch("path"), _1] }
  end

  def index(files)
    files.each_with_object({}) do |file, calls|
      file.fetch("calls").each do |entry|
        range, name, built = CallGap.key(entry)
        raise ArgumentError, "Incomplete call identity" unless name && range.all?(Integer)

        key = [file.fetch("path"), range, name, built]
        known = CallGap.typed?(entry) && !Sigfactory::InterfaceOnly.in?(entry["receiver_type"])
        # Two calls with the same range and spelling have no stable order.
        calls[key] = calls.key?(key) ? nil : known
      end
    end
  end

  def group(before, after)
    return nil if before.empty?

    left = index(before)
    right = index(after)
    matched = (left.keys & right.keys).reject { left[_1].nil? || right[_1].nil? }
    counts = [before, after].map do |files|
      stats = Sigfactory::Stats.call_coverage(files)
      { typed: stats.typed, total: stats.total, unpaired: stats.total - matched.size }
    end
    { before: counts.first, after: counts.last, matched: matched.size,
      gained: matched.count { !left[_1] && right[_1] }, lost: matched.count { left[_1] && !right[_1] } }
  end

  def test_sources(root)
    pending = Dir.children(root) & %w[test spec]
    sources = []
    until pending.empty?
      path = pending.pop
      full = File.join(root, path)
      stat = File.lstat(full)
      if stat.directory?
        Dir.each_child(full) { |name| pending << File.join(path, name) }
      elsif stat.symlink?
        raise ArgumentError, "Use a test tree without symbolic links"
      elsif stat.file? && path.end_with?(".rb")
        sources << path
      end
    end
    sources
  end

  def test_settings(root, files)
    facts = JSON.parse(File.read(File.join(root, ".sigfactory/facts.json")))
    raise ArgumentError, "Prepare the copy with check_tests enabled" unless facts.fetch("check_tests") == true

    expected = test_sources(root)
    raise ArgumentError, "No test sources" if expected.empty?
    raise ArgumentError, "Different test file sets" unless expected.sort == files.keys.grep(%r{\A(?:test|spec)/.*\.rb\z}m).sort

    %w[infer_types check_templates].map { facts.fetch(_1) }
  end

  def compare(before, after, roots: nil)
    raise ArgumentError, "Different Ruby file sets" unless before.keys.sort == after.keys.sort

    if roots
      settings = [before, after].zip(roots).map { |files, root| test_settings(root, files) }
      raise ArgumentError, "Different generation settings" unless settings.first == settings.last
    end

    tests, application = before.keys.partition { _1.start_with?("test/", "spec/") }
    { test_inputs_checked: !roots.nil?, application: group(before.values_at(*application), after.values_at(*application)),
      tests: group(before.values_at(*tests), after.values_at(*tests)),
      limits: "Same sources required. Only unique matching calls count toward gains and losses. Absent groups are unknown. Without prepared copies test counts are exploratory." }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby typing_receivers.rb BEFORE/calls.json AFTER/calls.json [BEFORE_ROOT AFTER_ROOT]" unless [2, 4].include?(ARGV.size)
  roots = ARGV.last(2) if ARGV.size == 4
  puts JSON.pretty_generate(TypingReceivers.compare(*ARGV.first(2).map { TypingReceivers.read(_1) }, roots:))
end
