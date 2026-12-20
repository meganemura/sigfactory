# frozen_string_literal: true

# Only aggregate counts cross from the read-only measurement job into
# published history. An absent report and a failed check are distinct.
require "json"

module CoverageSummary
  def self.of(report)
    verified = report.fetch("verified").uniq.size
    total = report.dig("contract_methods", "total")
    generated = report.dig("generated_methods", "total")
    registry = report.fetch("registry").size
    interface = report.fetch("record_interface").size
    raise "Inconsistent coverage" unless verified + registry + interface == total &&
      generated >= verified && report.fetch("survivors") - report.fetch("declared") == total &&
      %w[contract_methods generated_methods].all? { report.dig(_1, "verified") == verified }

    { "status" => "checked", "verified" => verified, "contracts" => total, "generated" => generated,
      "registry" => registry, "interface" => interface, "withdrawn" => report.fetch("withdrawn") }
  end

  def self.attach(path, folder)
    document = JSON.parse(File.read(path))
    %w[verified_rbs shop_rbs].each do |key|
      file = File.join(folder, "#{key}.json")
      next unless File.file?(file)

      document.fetch("kpi")[key] = JSON.parse(File.read(file))
    end
    File.write(path, JSON.generate(document) + "\n")
  end
end

if $PROGRAM_NAME == __FILE__
  if ARGV.first == "attach"
    CoverageSummary.attach(*ARGV.drop(1))
  else
    puts JSON.generate(CoverageSummary.of(JSON.parse(STDIN.read)))
  end
end
