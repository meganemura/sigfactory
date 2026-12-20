# frozen_string_literal: true

require "json"
require "open3"
require "tmpdir"
require "fileutils"
require "digest"

module CheckSqlSelection
  module_function

  DIGESTS = %w[032af25980a50f3609dd3f31f42246e429e354a842da19df830f1cb7367ce79d
               61589585d4e97348e98d6af5c4a451403b1450e45a7e966b0c4e418ef7fc5349].freeze

  def sources(root, tmp)
    dir = File.join(tmp, "app/models")
    FileUtils.mkdir_p(dir)
    %w[issue issue_assigner].each { |name| FileUtils.cp(File.join(root, "app/models/#{name}.rb"), dir) }
    %w[skip_missing_repo batch_refill sql_selection].filter_map do |name|
      log, status = Open3.capture2e("git", "apply", File.join(__dir__, "#{name}.patch"), chdir: tmp)
      raise log unless status.success?
      Digest::SHA256.file(File.join(dir, "issue_assigner.rb")).hexdigest unless name == "skip_missing_repo"
    end
  end

  def certificate(data)
    raise "runtime" unless data.fetch_values("postgres", "rails") == %w[170012 8.1.4.1]
    raise "wrong versions" unless data.fetch("digests") == DIGESTS
    sets = (0..7).map { |mask| (1..3).select { |id| mask[id - 1] == 1 } }
    grid = sets.product([false, true], sets, (0..4).to_a)
    rows = data.fetch("rows")
    raise "incomplete grid" unless rows.map { _1.first(4) } == grid
    src = +"import SqlSelection\nopen Sigfactory.SqlSelection\n"
    rows.each do |row|
      raise "wrong arity" unless row.size == 6
      blocked, poison, seen, limit, before, after = row
      [before, after].each_with_index do |page, index|
        raise "bad page" unless page.is_a?(Array) && page.all? { _1.is_a?(Integer) && _1.positive? }
        src << "example : pageMatches (fixture #{index == 1} #{blocked} #{poison} #{seen}) " \
               "#{page} #{limit} = true := by decide\n"
      end
    end
    %w[poisoned corrected unchanged next_pool progress witness run_exists sql_fills].each { src << "#print axioms #{_1}\n" }
    src
  end

  def verify(root, data)
    src = certificate(data)
    Dir.mktmpdir do |tmp|
      raise "wrong patch" unless sources(root, tmp) == DIGESTS
      %w[BatchRefill SqlSelection].each { FileUtils.cp(File.expand_path("../lean/#{_1}.lean", __dir__), tmp) }
      file = File.join(tmp, "SqlReplay.lean")
      File.write(file, src)
      runner = File.expand_path("../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => tmp }, runner, "--check", file)
      raise "SQL replay failed #{log[0, 600]}" unless status.success? && !log.include?("sorryAx")
    end
    data.fetch("rows").count { |row| row[4].empty? && !row[5].empty? }
  end
end

if $PROGRAM_NAME == __FILE__
  puts "#{CheckSqlSelection.verify(ARGV.fetch(0), JSON.load_file(ARGV.fetch(1)))} empty pages recovered"
end
