# frozen_string_literal: true

require_relative "measure"
require_relative "audit"

# A private worklist. No test value, booted return or product type enters
# the solution. Only inspect method locations *after* computing the table.
root, output, product = ARGV
source = Input.read(root)
tr = Protocols.new(hypotheses: [])
tr.enabled = %w[bool str int]
plan = IvarChecker.new.build_result_plan(tr.translate(source), hypotheses: [], translator: tr)
rows, calls, cert = solve(plan, true, tr.body_names.values.reduce(Set.new, :|))
audit = BodyAudit.new(product) if product
snapshot = Hash.new(0)
lines = Dir.glob("app/**/*.rb", base: root).reject { _1.start_with?("vendor/") }.sort.flat_map do |file|
  (1..(File.read(File.join(root, file)).count("\n") + 1)).map { [file, _1] }
end
File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) do |f|
  rows.each do |(owner, method), spelling|
    status = audit ? audit.status(owner, method) : :not_checked
    snapshot[status] += 1
    f.puts ["body", owner, method, spelling, status].join("\t")
  end
  calls.each { f.puts ["dispatch", _1].join("\t") }
  cert.sites.each do |site, kind|
    tag, name, line = tr.classified.fetch(site)
    raise "Site mismatch" unless tag == kind

    file, index = lines.fetch(line - 1)
    f.puts [kind, file, index, name, site].join("\t")
  end
end
puts "#{File.basename(root)}: #{rows.size} bodies #{snapshot}, #{calls.size} dispatch names"
puts "tagged #{tr.classified.values.map(&:first).tally}, retained #{cert.sites.values.tally}"
