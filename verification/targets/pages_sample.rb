# frozen_string_literal: true

# Run in a disposable gem_app.sh copy. Publish only aggregate numbers.
require "bundler"
require "open3"
require "time"
require_relative "declaration_coverage"
require_relative "../metrics/test_call_counts"

module PagesSample
  # Every finished form of a type that is off unless a switch turns it on:
  # what is untyped here has no form yet. A new form joins with its switch.
  FORMS = %w[BOT_RESULTS TUPLE_RESULTS LITERAL_RESULTS].to_h { ["SIGFACTORY_#{_1}", "1"] }.freeze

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
    shapes = rows.each_line.map do |row|
      one = JSON.parse(row)
      said = one.values.grep(String).find { _1.include?("`") }.to_s
      place = one.values.grep(String).find { _1.end_with?(".rb", ".erb", ".rake") }.to_s[%r{\A(?:app|lib|config|test|spec|sig)\b}].to_s
      form = said.scan(/`([^`]*)`/).flatten.map do |part|
        names = part.scan(/(?:::)?[A-Z]\w*(?:::\w+)*/).map { _1.delete_prefix("::") }.uniq
        kept = %w[String Integer Array Symbol Hash]
        text = part.gsub(/(?:::)?[A-Z]\w*(?:::\w+)*/) { |name| (plain = name.delete_prefix("::")).end_with?("::_Unsaved") ? "Unsaved" : (kept.include?(plain) ? plain : "C#{names.index(plain)}") }
        text.match?(/\A[a-z_]\w*[?!=]?\z/) && text != "nil" ? "m" : text.gsub(/\b(?!nil\b|untyped\b|bool\b|Unsaved\b|String\b|Integer\b|Array\b|Symbol\b|Hash\b|C\d+\b)\w+\b/, "w")
      end
      [one["id"], place, form].join(" ")[0, 200]
    end
    slots.merge(diagnostics: rows.each_line.count, shapes: shapes.tally, calls: calls.slice("typed", "interface", "total"), partial: stopped || calls.fetch("incomplete"))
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
      versions[match[1]] = match[2] if match
    end
    report = { at: Time.now.utc.iso8601, pin:, sha:, files: files.size, versions: }
    report[:patch] = patch unless patch.empty?
    if (dir = ENV["SIGFACTORY_SAMPLE_DIR"])
      report[:init_cost] = resources(File.join(dir, "init.time"))
    end
    report[:default] = snapshot(app, inventory)
    save(output, report)

    File.open("#{app}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.infer_types = true" }
    read(app, "rbs")
    report[:body] = snapshot(app, inventory)
    save(output, report)

  end
end

PagesSample.run(*ARGV) if $PROGRAM_NAME == __FILE__
