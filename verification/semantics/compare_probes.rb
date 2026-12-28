# frozen_string_literal: true

require_relative "compare_derived"

module ProbePlans
  extend self
  BASE = File.join(CompareDerived::ROOT, "test/fixture/shop")
  SHOP = Dir.glob("app/**/*.rb", base: BASE).to_h { |p| [p, File.read(File.join(BASE, p))] }

  def shop(spec)
    files = SHOP.merge(spec.fetch("write", {}))
    spec.fetch("insert", []).each do |path, anchor, text|
      next unless path.end_with?(".rb")
      source = files.fetch(path) { File.read(File.join(BASE, path)) }
      raise "missing anchor" unless source.include?(anchor)
      files[path] = source.sub(anchor) { text + anchor }
    end
    files
  end

  def sources(file)
    holder = Module.new
    holder.module_eval(File.read(file), file)
    return [shop(holder.const_get(:SHOP, false))] if holder.const_defined?(:SHOP, false)

    holder.const_get(:CASES, false).map do |_, src, *|
      src.is_a?(Hash) ? src : { "probe.rb" => src }
    end
  end

  def all
    files = Dir.glob("#{CompareDerived::ROOT}/test/probes/**/*cases*.rb")
    count = 0
    plans = []
    files.each do |file|
      sources(file).each do |items|
        source = items.sort.filter_map { |path, text| text if path.end_with?(".rb") }.join("\n")
        plans.concat CompareDerived.plans_for(source)
        count += 1
      end
    end
    puts JSON.generate(files: files.size, sources: count)
    plans
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  CompareDerived.compare("probes", ProbePlans.all)
end
