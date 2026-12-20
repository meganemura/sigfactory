# frozen_string_literal: true

require_relative "check_change_callers"

module CheckSkipMissingRepo
  module_function

  BEFORE = CheckChangeCallers::FILES.transform_keys { _1.delete_suffix(".rb") }.merge(
    "issue_assigner" => "9c45af402a2d3a9a3ec570f9841298822783b8870075a096af4ab6b92e89ceb9"
  ).freeze
  AFTER = BEFORE.merge(
    "issue" => "7d133d892f8fe3f9096f6f17a67a6a566fad8b9cdb0b712554fde7c27c1cedec",
    "issue_assigner" => "1316c61270b727db426f5d57516c353c9c87ec2a962928086a1cc8251674ec4e"
  ).freeze
  MODES = %w[update comments valid offline assign reject].freeze
  INPUTS = (0...64).map { "%06b" % _1 }.freeze

  def certificate(data)
    source = +"import SkipMissingRepo\nopen Sigfactory.SkipMissingRepo\n"
    raise "wrong versions" unless data.keys.sort == %w[after before]
    { "before" => BEFORE, "after" => AFTER }.each do |version, files|
      sample = data.fetch(version)
      raise "wrong runtime" unless sample.fetch_values("ruby", "rails") == %w[3.4.10 8.1.4.1]
      raise "wrong sources" unless sample.fetch("files") == files
      rows = sample.fetch("rows")
      raise "wrong modes" unless rows.keys.sort == MODES.sort
      MODES.each do |mode|
        grid = rows.fetch(mode)
        raise "incomplete grid" unless grid.keys.sort == INPUTS
        grid.each do |bits, events|
          args = bits.chars.map { _1 == "1" }.join(", ")
          trace = events.map { CheckChangeCallers.literal(_1) }.join(", ")
          source << "example : run #{version == 'after'} .#{mode} ⟨#{args}⟩ = [#{trace}] := rfl\n"
        end
      end
    end
    source << "#print axioms repair\n#print axioms preserve_success\n#print axioms no_request_or_write\n"
  end

  def verify(root, data)
    source = certificate(data)
    Dir.mktmpdir do |tmp|
      models = File.join(tmp, "app/models")
      FileUtils.mkdir_p(File.join(models, "github_fetcher"))
      BEFORE.each_key { |name| FileUtils.cp(File.join(root, "app/models/#{name}.rb"), File.join(models, "#{name}.rb")) }
      [BEFORE, AFTER].each do |files|
        if files == AFTER
          patch = File.expand_path("skip_missing_repo.patch", __dir__)
          log, status = Open3.capture2e("git", "apply", patch, chdir: tmp)
          raise log unless status.success?
        end
        files.each do |name, digest|
          raise "source mismatch #{name}" unless Digest::SHA256.file(File.join(models, "#{name}.rb")).hexdigest == digest
        end
      end
      %w[NilAssociation SafeNavigationChange ChangeCallers SkipMissingRepo].each do |name|
        FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), tmp)
      end
      file = File.join(tmp, "SkipReplay.lean")
      File.write(file, source)
      runner = File.expand_path("../../bin/lean-run", __dir__)
      log, status = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => tmp }, runner, "--check", file)
      raise "Lean replay failed #{log[0, 500]}" unless status.success? && !log.include?("sorryAx")
    end
    MODES.to_h do |mode|
      kept = INPUTS.count { |key| data.dig("before", "rows", mode, key) == data.dig("after", "rows", mode, key) }
      [mode, { preserved: kept, deferred: INPUTS.size - kept }]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(CheckSkipMissingRepo.verify(ARGV.fetch(0), JSON.load_file(ARGV.fetch(1))))
end
