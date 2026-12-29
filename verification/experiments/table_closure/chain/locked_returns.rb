# frozen_string_literal: true

require_relative "package_dispatch"

module Chain
  class LockedReturns < PackageDispatch
    def self.specs(text)
      section = nil
      text.each_line.each_with_object(Set.new) do |line,out|
        section = line.strip if line.match?(/^[A-Z]/)
        next unless section == "GEM"
        match = line.match(/^    ([\w.-]+) \(([^\s()]+)\)\s*$/)
        out << "#{match[1]}-#{match[2]}" if match
      end
    end

    def self.locked(table,dir,root)
      versions = specs(File.read(File.join(root,"Gemfile.lock")))
      retained = Set.new
      all = inventory(table,dir) do |package,keys|
        next unless package.start_with?(File.realpath(dir) + "/ruby/")
        next unless File.basename(File.dirname(package)) == "gems"
        retained.merge(keys) if versions.include?(File.basename(package))
      end
      p [all.size,retained.size]
      retained
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(5).to_a
  tables = []
  indices = inputs.map do |root,_,probe,dir,_|
    table = JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules")
    tables << table
    Chain::LockedReturns.locked(table,dir,root)
  end
  runs,scans = inputs.map { |root,project,*| Chain::LockedReturns.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::LockedReturns.report(data,scans,indices,inputs.map(&:last),tables)
end
