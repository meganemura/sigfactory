# frozen_string_literal: true

# Run in a disposable gem_app.sh copy. Publish only aggregate numbers.
require "bundler"
require "open3"
require "time"
require_relative "declaration_coverage"

module PagesSample
  def self.read(app, *args, statuses: [0])
    text, status = Open3.capture2(Bundler.unbundled_env.merge("RAILS_ENV" => "test"),
                                  "bundle", "exec", "sigfactory", *args, chdir: app, unsetenv_others: true)
    raise "failed #{args.first}" unless statuses.include?(status.exitstatus)

    text
  end

  def self.snapshot(app, inventory)
    signatures = Dir.glob("#{app}/sig/sigfactory/**/*.rbs").sort.map { File.read(_1) }
    slots = inventory.measure(signatures)
    raise "no usable RBS" unless slots[:total]

    stats = JSON.parse(read(app, "stats", "--frozen", "--json"))
    returns = stats.fetch("type_coverage")
    raise "different return inventory" unless %i[typed total].all? { slots[:results][_1] == returns.fetch(_1.to_s) }

    calls = stats.fetch("call_coverage")
    rows = read(app, "check", "--json", "--no-baseline", "--frozen", statuses: [0, 1])
    stopped = rows.each_line.any? { JSON.parse(_1).fetch("id") == "Sigfactory::NotChecked" }
    slots.merge(calls: calls.slice("typed", "total"), partial: stopped || calls.fetch("incomplete"))
  end

  def self.save(output, report)
    File.write("#{output}.tmp", JSON.generate(report))
    File.rename("#{output}.tmp", output)
    setting = report.key?(:body) ? :body : :default
    puts JSON.generate(report.slice(:at, :pin, :sha, :files, :versions, setting))
  end

  def self.run(app, pin, sha, output)
    patterns = Sigfactory::Init::CHECKED.map { "#{_1}/**/*.rb" }
    files = Dir.glob(patterns, base: app).sort.to_h { [_1, File.read(File.join(app, _1))] }
    abort "missing sources" if files.empty?
    inventory = DeclarationCoverage.new(files)
    versions = { "ruby" => RUBY_VERSION }
    File.foreach("#{app}/Gemfile.lock") do |line|
      match = line.match(/\A    (rails|rbs|scarp|steep) \(([0-9][0-9A-Za-z.]*)\)/)
      versions[match[1]] = match[2] if match
    end
    report = { at: Time.now.utc.iso8601, pin:, sha:, files: files.size, versions: }
    report[:default] = snapshot(app, inventory)
    save(output, report)

    File.open("#{app}/config/sigfactory.rb", "a") { _1.puts "\nSigfactory.types_from_bodies = true" }
    read(app, "rbs")
    report[:body] = snapshot(app, inventory)
    save(output, report)
  end
end

PagesSample.run(*ARGV) if $PROGRAM_NAME == __FILE__
