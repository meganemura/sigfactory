# frozen_string_literal: true

# Run in a disposable gem_app.sh copy. Publish only aggregate numbers.
require "bundler"
require "open3"
require "time"
require_relative "declaration_coverage"
require_relative "../metrics/test_call_counts"
require_relative "../metrics/value_counts"

module PagesSample
  # Every finished form of a type that is off unless a switch turns it on:
  # what is untyped here has no form yet. A new form joins with its switch.
  # The flags of scarp that sigfactory leaves off are among them.
  FORMS = %w[BOT_RESULTS TUPLE_RESULTS LITERAL_RESULTS].to_h { ["SIGFACTORY_#{_1}", "1"] }.merge("SIGFACTORY_SCARP_FLAGS" => "all").freeze

  def self.read(app, *args, statuses: [0], switches: {})
    timer = []
    if (dir = ENV["SIGFACTORY_SAMPLE_DIR"]) && args.first == "stats"
      timer = ["/usr/bin/time", "-f", "%e %M", "-o", File.join(dir, "stats.time")]
    end
    text, status = Open3.capture2(Bundler.unbundled_env.merge("RAILS_ENV" => "test", **switches),
                                  *timer, "bundle", "exec", "sigfactory", *args, chdir: app, unsetenv_others: true)
    raise "failed #{args.first}" unless statuses.include?(status.exitstatus)

    text
  end

  def self.resources(file)
    raw = File.read(file).strip
    return unless /\A[0-9]+(?:[.,][0-9]+)? [1-9][0-9]*\z/.match?(raw)

    elapsed, rss = raw.split
    { seconds: elapsed.tr(",", ".").to_f, peak_kib: rss.to_i }
  end

  def self.snapshot(app, inventory, switches = {})
    signatures = Dir.glob("#{app}/sig/sigfactory/**/*.rbs").sort.map { File.read(_1) }
    slots = inventory.measure(signatures)
    raise "no usable RBS" unless slots[:total]

    stats = JSON.parse(read(app, "stats", "--frozen", "--json", *DeclarationCoverage.folders(app), switches:))
    if (dir = ENV["SIGFACTORY_SAMPLE_DIR"])
      slots[:stats_cost] = resources(File.join(dir, "stats.time"))
    end
    returns = stats.fetch("type_coverage")
    raise "different return inventory: #{slots[:results]} here, #{returns.slice("typed", "total")} in stats" unless %i[typed total].all? { slots[:results][_1] == returns.fetch(_1.to_s) }

    calls = stats.fetch("call_coverage")
    rows = read(app, "check", "--json", "--no-baseline", "--frozen", statuses: [0, 1], switches:)
    stopped = rows.each_line.any? { JSON.parse(_1).fetch("id") == "Sigfactory::NotChecked" }
    slots.merge(value_coverage: ValueCounts.from_stats(stats.fetch("value_coverage")),
                calls: calls.slice("typed", "interface", "total"), partial: stopped || calls.fetch("incomplete"))
  end

  # Run last, so the test signatures never enter an application count.
  def self.test_calls(app)
    File.open("#{app}/config/sigfactory.rb", "a") do |file|
      file.puts "\nSigfactory.infer_types = false", "Sigfactory.check_tests = true"
    end
    script = File.expand_path("test_calls.rb", __dir__)
    text, status = Open3.capture2(Bundler.unbundled_env.merge("RAILS_ENV" => "test"),
                                 "bundle", "exec", "ruby", script, chdir: app, unsetenv_others: true)
    raise "failed to measure tests" unless [0, 1].include?(status.exitstatus)

    TestCallCounts.extract(JSON.parse(text))
  end

  # Run after test_calls, which changes the copy's inference setting.
  def self.with_tests(app)
    paths = DeclarationCoverage.folders(app) | %w[test spec].select { File.directory?(File.join(app, _1)) }
    expected = Dir.glob(paths.map { "#{_1}/**/*.rb" }, base: app).uniq.size
    File.open("#{app}/config/sigfactory.rb", "a") do |file|
      file.puts "\nSigfactory.infer_types = true", "Sigfactory.check_tests = true"
    end
    stats = JSON.parse(read(app, "stats", "--json", *paths))
    values = ValueCounts.from_stats(stats.fetch("value_coverage"))
    return { "reason" => "file_count_mismatch" } if values["files"] && values["files"] != expected

    values
  end

  def self.save(output, report)
    File.write("#{output}.tmp", JSON.generate(report))
    File.rename("#{output}.tmp", output)
    setting = %i[forms body default].find { report.key?(_1) }
    puts JSON.generate(report.slice(:at, :pin, :patch, :sha, :files, :versions, setting))
  end

  # patch: the digest of the patch the app was measured with, if it has one.
  def self.run(app, pin, sha, output, patch = "")
    files = DeclarationCoverage.sources(app)
    abort "missing sources" if files.empty?
    inventory = Sigfactory::TypeBreakdown.new(files)
    versions = { "ruby" => RUBY_VERSION }
    File.foreach("#{app}/Gemfile.lock") do |line|
      match = line.match(/\A    (rails|rbs|scarp|steep) \(([0-9][0-9A-Za-z.]*)\)/)
      # A lock for one platform can have only the native scarp entry.
      match ||= line.match(/\A    (scarp) \(([0-9][0-9A-Za-z.]*)-(?:x86_64-linux-gnu|aarch64-linux-gnu|arm64-darwin)\)\s*\z/)
      versions[match[1]] = match[2] if match
    end
    report = { at: Time.now.utc.iso8601, pin:, sha:, files: files.size, versions: }
    report[:patch] = patch unless patch.empty?
    # What `all` of FORMS stands for with the scarp of this run, so a later
    # number with more flags is not read beside this one as the same count.
    report[:scarp_flags] = Sigfactory::ScarpProject.extensions(FORMS.fetch("SIGFACTORY_SCARP_FLAGS"))
    if (dir = ENV["SIGFACTORY_SAMPLE_DIR"])
      report[:init_cost] = resources(File.join(dir, "init.time"))
    end
    report[:default] = snapshot(app, inventory)
    save(output, report)

    File.open("#{app}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.infer_types = true" }
    read(app, "rbs")
    report[:body] = snapshot(app, inventory)
    save(output, report)

    read(app, "rbs", switches: FORMS)
    report[:forms] = snapshot(app, inventory, FORMS)
    save(output, report)

    if Dir.glob("#{app}/{spec,test}/**/*.rb").any?
      report[:test_calls] = test_calls(app)
      save(output, report)
      report[:value_measured_at] = Time.now.utc.iso8601
      begin
        report[:value_coverage] = with_tests(app)
      rescue StandardError
        report[:value_coverage] = { "reason" => "stats_failed" }
        save(output, report)
        raise
      end
      save(output, report)
    end
  end
end

PagesSample.run(*ARGV) if $PROGRAM_NAME == __FILE__
