# frozen_string_literal: true

require "digest"
require "json"

# An evidence check for a reviewed implementation, separate from dispatch.
# Never classify a different build as reviewed from the premise text alone.
module Evidence
  GEM = "sqlite3-2.10.2-x86_64-linux-gnu"
  PREMISE = "SQLite3::Database#changes gives an Integer, as the sqlite3 gem's C code makes it"
  DATABASE = "70bd40f1611be83929a90da5fb86f09ec3a56f470351a8a12445e4108fc1da47"
  INTEGER = "64fbb1f7f7e8262d1cb82a5a706a2f430b37569fa39406499472ae1e210dc6ce"
  ARCHIVE = "ca92731ab464df9cae503fa1a439a549e2724f6953c8c05a7769b59366e38f15"

  def self.check(lock, roots, archive, gem_dir, header)
    raise "Wrong lock" unless File.readlines(lock, chomp: true).include?("    sqlite3 (2.10.2-x86_64-linux-gnu)")
    raise "Wrong installation" unless File.basename(gem_dir) == GEM
    raise "Wrong package" unless Digest::SHA256.file(archive).hexdigest == ARCHIVE
    source = File.join(gem_dir, "ext/sqlite3/database.c")
    raise "Unreviewed extension" unless Digest::SHA256.file(source).hexdigest == DATABASE
    raise "Unreviewed conversion" unless Digest::SHA256.file(header).hexdigest == INTEGER

    rows = File.readlines(roots).map { JSON.parse(_1) }
    matches = rows.select { _1["source"] == "library" && _1["premise"] == PREMISE }
    raise "No unique root" unless matches.one?

    puts "Reviewed implementation, #{matches.first.fetch("count")} subjects. Dispatch remains conditional."
  end
end

Evidence.check(*ARGV) if $PROGRAM_NAME == __FILE__
